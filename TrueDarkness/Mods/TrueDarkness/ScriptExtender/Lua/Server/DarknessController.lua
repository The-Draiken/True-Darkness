local MindClawLegendaryStackId = "LEGENDARYACTION_CRE_GITHYANKIINQUISITOR_VLAAKITHSMINDSWORD"
local MindClawSuppressedStatuses = {}

---@param statusId string|nil
---@return boolean
local function IsMindClawLegendaryStatus(statusId)
    if not statusId or statusId == "" then
        return false
    end

    local status = Ext.Stats.Get(statusId)
    return statusId == MindClawLegendaryStackId
        or (status and status.StackId == MindClawLegendaryStackId)
end

---@param statusId string|nil
---@return boolean
local function IsMindClawSuppressionTriggerStatus(statusId)
    if not statusId or statusId == "" then
        return false
    end

    if IsMindClawLegendaryStatus(statusId)
        or statusId == "DARKNESS_STATUS"
        or statusId == "BLINDED_DARKNESS"
        or statusId == "HEAVILY_OBSCURED_STATUS"
    then
        return true
    end

    local status = Ext.Stats.Get(statusId)
    return status ~= nil
        and (status.Using == "DARKNESS_STATUS"
            or status.Using == "BLINDED_DARKNESS"
            or status.Using == "HEAVILY_OBSCURED_STATUS")
end

---@param characterGuid string|nil
---@return boolean
local function IsDarknessBlinded(characterGuid)
    if not characterGuid or characterGuid == "" then
        return false
    end

    return GetEntityStatus(characterGuid, "DARKNESS_STATUS") ~= nil
        or GetEntityStatus(characterGuid, "BLINDED_DARKNESS") ~= nil
        or GetEntityStatus(characterGuid, "HEAVILY_OBSCURED_STATUS") ~= nil
end

---@param characterGuid string
---@return table
local function GetActiveMindClawStatuses(characterGuid)
    local mindClawStatuses = {}
    local entity = Ext.Entity.Get(characterGuid)

    if entity and entity.StatusContainer and entity.StatusContainer.Statuses then
        for _, statusId in pairs(entity.StatusContainer.Statuses) do
            if IsMindClawLegendaryStatus(statusId) then
                table.insert(mindClawStatuses, statusId)
            end
        end
    end

    return mindClawStatuses
end

---@param characterGuid string
---@param statusId string
local function StoreSuppressedMindClawStatus(characterGuid, statusId)
    MindClawSuppressedStatuses[characterGuid] = MindClawSuppressedStatuses[characterGuid] or {}
    MindClawSuppressedStatuses[characterGuid][statusId] = true
end

---@param characterGuid string|nil
---@param statusId string|nil
local function SuppressMindClawsIfNeeded(characterGuid, statusId)
    characterGuid = GetShortGuid(characterGuid)

    if not characterGuid or not IsDarknessBlinded(characterGuid) then
        return
    end

    if IsMindClawLegendaryStatus(statusId) then
        StoreSuppressedMindClawStatus(characterGuid, statusId)
        Osi.RemoveStatus(characterGuid, statusId)
        Log("Suppressed W'wargaz Mind-Claws status: %s", statusId)
        return
    end

    for _, mindClawStatus in ipairs(GetActiveMindClawStatuses(characterGuid)) do
        StoreSuppressedMindClawStatus(characterGuid, mindClawStatus)
        Osi.RemoveStatus(characterGuid, mindClawStatus)
        Log("Suppressed active W'wargaz Mind-Claws status: %s", mindClawStatus)
    end
end

---@param characterGuid string|nil
local function SuppressMindClawsIfStillObscured(characterGuid)
    SuppressMindClawsIfNeeded(characterGuid, nil)
end

---@param characterGuid string|nil
local function RestoreMindClawsIfAllowed(characterGuid)
    characterGuid = GetShortGuid(characterGuid)

    if not characterGuid or IsDarknessBlinded(characterGuid) then
        return
    end

    local suppressedStatuses = MindClawSuppressedStatuses[characterGuid]
    if not suppressedStatuses then
        return
    end

    if #GetActiveMindClawStatuses(characterGuid) == 0 then
        for statusId, _ in pairs(suppressedStatuses) do
            Osi.ApplyStatus(characterGuid, statusId, -1, 1)
            Log("Restored W'wargaz Mind-Claws status: %s", statusId)
        end
    end

    MindClawSuppressedStatuses[characterGuid] = nil
end

function OnStatusApplied(objectGuid, statusId)
    SuppressMindClawsIfNeeded(objectGuid, statusId)

    if IsMindClawSuppressionTriggerStatus(statusId) then
        SetTimer(50, SuppressMindClawsIfStillObscured, objectGuid)
        SetTimer(250, SuppressMindClawsIfStillObscured, objectGuid)
    end

    local status = Ext.Stats.Get(statusId)

    if not status or status.AuraRadius == "" then
        Log("Failed to get status: %s", statusId)
        return
    end

    if statusId == "DARKNESS_TECHNICAL" or (status.Using and status.Using == "DARKNESS_TECHNICAL") then
        -- Store items that have active Darkness statuses in a persistent ModVar
        local statusDarkness = GetEntityStatus(objectGuid, "DARKNESS")

        DarknessParents[objectGuid] = {
            Radius = status.AuraRadius,
            Darkness = statusDarkness,
            Type = "Darkness",
            Active = true
        }

        SavePersistence()

        Log("Darkness cast on item: %s", objectGuid)

        -- Apply Darkness to all equipped weapons when it's cast on self to support changing weapon sets
        local characterGuid = GetWeaponWielderGuid(objectGuid)

        if characterGuid then
            local characterWeapons = GetAllCharacterWeaponGuids(characterGuid)

            for weapon, _ in pairs(characterWeapons) do
                Osi.ApplyStatus(weapon, statusDarkness, -1, 1) -- TODO Handle dual wielding better, so it doesn't affect performance

                Log("Applied DARKNESS on secondary weapon: %s", weapon)
            end
        else
            Log("Failed to get weapon wielder for: %s", objectGuid)
        end
    elseif statusId == "DARKNESS" or (status.Using and status.Using == "DARKNESS") then
        -- Store Darkness helper objects summoned by the spell in a persistent ModVar
        local entity = Ext.Entity.Get(objectGuid)

        if entity and entity.ServerItem and entity.ServerItem.Template and entity.ServerItem.Template.Id then
            local templateId = entity.ServerItem.Template.Id

            if templateId == DarknessHelperObject then
                DarknessParents[objectGuid] = {
                    Radius = status.AuraRadius,
                    Darkness = statusId,
                    Type = "Darkness",
                    Active = true
                }

                SavePersistence()

                Log("Darkness spawned into world: %s", objectGuid)
            end
        else
            Log("Failed to get template id of: %s", objectGuid)
        end
    elseif statusId == "VOID_AURA" then
        -- Store Hunger of Harad in persistence
        -- Doesn't need any checks because status is only ever applied to helper object
        DarknessParents[objectGuid] = {
            Radius = status.AuraRadius,
            Type = "Hadar",
            Active = true
        }

        SavePersistence()

        Log("Hunger of Hadar spawned into world: %s", objectGuid)
    elseif statusId == "DARKNESS_REMOVE" then
        local statusDarkness = GetEntityStatus(objectGuid, "DARKNESS")
        local statusTechnical = GetEntityStatus(objectGuid, "DARKNESS_TECHNICAL")

        if statusTechnical then
            Osi.RemoveStatus(objectGuid, statusTechnical)

            Log("Daylight dispelled Darkness from item: %s", objectGuid)
        elseif statusDarkness then
            Osi.RemoveStatus(objectGuid, statusDarkness)

            Log("Daylight dispelled Darkness from: %s", objectGuid)
        end
    end
end

--- Kill helper object summoned by Darkness spell to clear concentration
local function DestroyDarknessHelper(objectGuid)
    if objectGuid ~= nil then
        if Ext.Entity.Get(objectGuid) then
            Osi.Die(objectGuid)
            SavePersistence()

            Log("Destroyed Darkness helper")
        else
            Log("Failed to destroy Darkness helper: Already destroyed")
        end
    else
        Log("Failed to destroy Darkness helper: Invalid guid")
    end
end

function OnStatusRemoved(objectGuid, statusId)
    RestoreMindClawsIfAllowed(objectGuid)

    local status = Ext.Stats.Get(statusId)

    if not status or status.AuraRadius == "" then
        Log("Failed to get status: %s", statusId)
        return
    end

    if statusId == "DARKNESS_TECHNICAL" or (status.Using and status.Using == "DARKNESS_TECHNICAL") then
        -- Remove Darkness items from persistence on status removed
        local statusDarkness = DarknessParents[objectGuid].Darkness

        DarknessParents[objectGuid] = nil
        SavePersistence()

        Log("Object lost Darkness status: %s", objectGuid)

        -- Remove Darkness from all equipped weapons
        local characterGuid = GetWeaponWielderGuid(objectGuid)

        if characterGuid then
            local characterWeapons = GetAllCharacterWeaponGuids(characterGuid)

            for weapon, v in pairs(characterWeapons) do
                Osi.RemoveStatus(weapon, statusDarkness)

                Log("Removed DARKNESS from secondary weapon: %s", weapon)
            end
        else
            Log("Failed to get weapon wielder for: %s", objectGuid)
        end
    elseif statusId == "DARKNESS" or (status.Using and status.Using == "DARKNESS") then
        local entity = Ext.Entity.Get(objectGuid)

        if entity and entity.ServerItem and entity.ServerItem.Template and entity.ServerItem.Template.Id then
            local templateId = entity.ServerItem.Template.Id

            if templateId == DarknessHelperObject then
                -- Destroy helper object spawned by the spell
                DarknessParents[objectGuid] = nil
                SetTimer(5000, DestroyDarknessHelper, objectGuid)

                Log("Darkness helper started destroy: %s", objectGuid)
            end
        end
    elseif statusId == "VOID_AURA" then
        DarknessParents[objectGuid] = nil

        Log("Hunger of Hadar was destroyed: %s", objectGuid)
        SavePersistence()
    elseif statusId == "DANCING_LIGHTS" then
        -- Darknss removes statuses from light spells <= lvl 2 using aura
        if Ext.Entity.Get(objectGuid) then
            -- Destroy helper object, which removes concentration
            Osi.Die(objectGuid)

            Log("Destroyed Dancing Lights helper")
        end
    elseif statusId == "MOONBEAM_AURA" then
        if Ext.Entity.Get(objectGuid) then
            Osi.Die(objectGuid)

            Log("Destroyed Moonbeam helper")
        end
    elseif statusId == "FLAME_BLADE" then
        if Ext.Entity.Get(objectGuid) then
            Osi.Die(objectGuid)

            Log("Destroyed Flame Blade item")
        end
    end
end

-- Remove Darkness status when item is added to inventory
function OnItemAdded(objectGuid)
    local status = GetEntityStatus(objectGuid, "DARKNESS")

    if status then
        if DarknessParents[objectGuid] then
            DarknessParents[objectGuid].Active = true
        end

        Osi.RemoveStatus(objectGuid, status)

        Log("Item with DARKNESS added to inventory: %s", objectGuid)
    end
end

function OnItemRemoved(objectGuid)
    local statusDarkness = GetEntityStatus(objectGuid, "DARKNESS")

    if statusDarkness then
        -- Remove Darkness if the item was a secondary weapon wielded by character
        Osi.RemoveStatus(objectGuid, statusDarkness)

        Log("Item with DARKNESS removed from inventory: %s", objectGuid)
    elseif GetEntityStatus(objectGuid, "DARKNESS_TECHNICAL") then
        -- Apply Darkness status when Darkness parent is taken out of the inventory
        statusDarkness = DarknessParents[objectGuid].Darkness

        Osi.ApplyStatus(objectGuid, statusDarkness, -1, 1)
        DarknessParents[objectGuid].Active = true

        Log("Darkness parent removed from inventory: %s", objectGuid)
    end
end

function OnEquipped(objectGuid, characterGuid)
    local item = Ext.Entity.Get(objectGuid)
    local statusDarkness = GetEntityStatus(objectGuid, "DARKNESS")

    if statusDarkness then
        Osi.RemoveStatus(objectGuid, statusDarkness)
    end

    if GetEntityStatus(objectGuid, "DARKNESS_TECHNICAL") then
        -- Apply Darkness when item is equipped
        statusDarkness = DarknessParents[objectGuid].Darkness

        Osi.ApplyStatus(objectGuid, statusDarkness, -1, 1)
        DarknessParents[objectGuid].Active = true

        Log("Darkness parent equipped: %s", objectGuid)

        local characterWeapons = GetAllCharacterWeaponGuids(characterGuid)

        for weapon, v in pairs(characterWeapons) do
            -- Apply Darkness to all equipped weapons when Darkness parent is equipped
            Osi.ApplyStatus(weapon, statusDarkness, -1, 1)

            Log("Applied DARKNESS on secondary weapon: %s", weapon)
        end
    elseif item and item.InventoryMember and item.InventoryMember.Inventory then
        local itemInventory = item.InventoryMember.Inventory

        -- Apply Darkness on equipped weapons if they share inventory with existing Darkness parent
        for darknessItemGuid, _ in pairs(DarknessParents) do
            local darknessItem = Ext.Entity.Get(darknessItemGuid)

            if darknessItem and darknessItem.InventoryMember and darknessItem.InventoryMember.Inventory then
                if itemInventory == darknessItem.InventoryMember.Inventory then
                    statusDarkness = DarknessParents[darknessItemGuid].Darkness
                    Osi.ApplyStatus(objectGuid, statusDarkness, -1, 1)

                    Log("Applied DARKNESS on secondary weapon: %s", objectGuid)
                end
            end
        end
    end
end

function OnUnequipped(objectGuid, characterGuid)
    local item = Ext.Entity.Get(objectGuid)
    local statusDarkness = GetEntityStatus(objectGuid, "DARKNESS")

    -- Check if item was unequipped into inventory and not dropped while equipped
    if item and item.InventoryMember and statusDarkness then
        if DarknessParents[objectGuid] then
            DarknessParents[objectGuid].Active = false
        end

        Osi.RemoveStatus(objectGuid, statusDarkness)

        Log("Darkness parent unequipped: %s", objectGuid)
    end

    -- Remove Darkness from all equipped weapons if Darkness parent was unequipped
    if GetEntityStatus(objectGuid, "DARKNESS_TECHNICAL") then
        local characterWeapons = GetAllCharacterWeaponGuids(characterGuid)

        for weapon, _ in pairs(characterWeapons) do
            Osi.RemoveStatus(weapon, statusDarkness)
            Log("Removed DARKNESS from secondary weapon: %s", weapon)
        end
    end
end

local BlindSightDistance = 3
local BlindShotRadius = 1.5
local BlindShotFallbackAC = 12
local EquipmentSlotRangedWeapon = 5
local EquipmentSlotOffhandRangedWeapon = 6
local NullGuid = "00000000-0000-0000-0000-000000000000"
local SurfaceProbeTemplate = "e01e030a-b0fe-4515-b5d1-b2365029c715"
local MindClawSummonTemplates = {
    ["764bb850-7feb-487c-9bf2-1b448e13f10e"] = true
}

local CasterCanSee
local IsCharacterTarget
local IsWithinBlindRange
local IsSightPathBlocked

local AbilityIdNames = {
    [2] = "Strength",
    [3] = "Dexterity",
    [4] = "Constitution",
    [5] = "Intelligence",
    [6] = "Wisdom",
    [7] = "Charisma"
}

local AbilityStatIndexes = {
    Strength = 2,
    Dexterity = 3,
    Constitution = 4,
    Intelligence = 5,
    Wisdom = 6,
    Charisma = 7
}

local BlindShotAoEPatterns = {
    "CreateExplosion",
    "CreateSurface",
    "SurfaceChange",
    "SpawnExtraProjectiles"
}

local BlindShotWeaponDamagePatterns = {
    "MainRangedWeapon",
    "OffhandRangedWeapon"
}

local BlindShotCoatingDamage = {
    DIPPED_FIRE = {Dice = "1d4", DamageType = "Fire"},
    DIPPED_POISON = {Dice = "1d4", DamageType = "Poison"},
    POISON_BASIC = {Dice = "1d4", DamageType = "Poison"},
    POISON_SERPENT_VENOM = {Dice = "1d4", DamageType = "Poison"},
    POISON_WYVERN = {Dice = "1d4", DamageType = "Poison"},
    POISON_WYVERN_DIPPED = {Dice = "1d4", DamageType = "Poison"},
    POISON_PURPLE_WORM = {Dice = "1d4", DamageType = "Poison"}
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

---@param stat table|nil
---@param field string
---@return string
local function GetStatField(stat, field)
    if not stat then
        return ""
    end

    local ok, value = pcall(function()
        return stat[field]
    end)

    if ok then
        return NormalizeStatText(value)
    end

    return ""
end

---@param spell table|nil
---@param field string
---@param visited table<string, boolean>|nil
---@return string
local function GetSpellFieldRecursive(spell, field, visited)
    if not spell then
        return ""
    end

    local fieldValue = GetStatField(spell, field)
    if fieldValue ~= "" then
        return fieldValue
    end

    local spellName = GetStatField(spell, "Name")
    if spellName ~= "" then
        visited = visited or {}
        if visited[spellName] then
            return ""
        end
        visited[spellName] = true
    end

    for _, linkField in ipairs({"RootSpellID", "SpellContainerID", "Using"}) do
        local linkName = GetStatField(spell, linkField)
        if linkName ~= "" then
            local parentSpell = Ext.Stats.Get(linkName)
            local parentValue = GetSpellFieldRecursive(parentSpell, field, visited)
            if parentValue ~= "" then
                return parentValue
            end
        end
    end

    return ""
end

---@param value string|nil
---@param patterns string[]
---@return boolean
local function StringContainsAny(value, patterns)
    value = NormalizeStatText(value)

    if value == "" then
        return false
    end

    for _, pattern in ipairs(patterns) do
        if string.find(value, pattern, 1, true) then
            return true
        end
    end

    return false
end

---@param spell table|nil
---@param flag string
---@return boolean
local function SpellHasFlag(spell, flag)
    if not spell then
        return false
    end

    local ok, spellFlags = pcall(function()
        return spell.SpellFlags
    end)

    if not ok or not spellFlags then
        return false
    end

    if type(spellFlags) == "string" then
        return string.find(spellFlags, flag, 1, true) ~= nil
    end

    if type(spellFlags) == "table" then
        for _, value in pairs(spellFlags) do
            if value == flag then
                return true
            end
        end
    end

    return false
end

---@param diceText string|nil
---@return integer
local function RollDiceString(diceText)
    diceText = NormalizeStatText(diceText):gsub("%s+", "")

    if diceText == "" then
        return 0
    end

    local total = 0
    local matched = false

    for diceCount, diceSides in diceText:gmatch("(%d*)[dD](%d+)") do
        matched = true
        local count = tonumber(diceCount)
        local sides = tonumber(diceSides)

        if not count or count < 1 then
            count = 1
        end

        if sides and sides > 0 then
            for _ = 1, count do
                local ok, roll = pcall(Osi.Random, sides)
                if ok and tonumber(roll) then
                    total = total + tonumber(roll) + 1
                else
                    total = total + math.random(sides)
                end
            end
        end
    end

    for flatBonus in diceText:gmatch("([%+%-]%d+)") do
        total = total + tonumber(flatBonus)
        matched = true
    end

    if not matched and tonumber(diceText) then
        return tonumber(diceText)
    end

    return total
end

---@param sides integer
---@return integer
local function RollDie(sides)
    if not sides or sides < 1 then
        return 1
    end

    local ok, roll = pcall(Osi.Random, sides)
    if ok and tonumber(roll) then
        return tonumber(roll) + 1
    end

    return math.random(sides)
end

---@param characterGuid string
---@return table|nil
local function GetEquipmentInventory(characterGuid)
    local character = Ext.Entity.Get(characterGuid)

    if character and character.InventoryOwner and character.InventoryOwner.Inventories then
        for _, inventory in ipairs(character.InventoryOwner.Inventories) do
            if inventory.InventoryData and inventory.InventoryData.Type == "Equipment" then
                return inventory
            end
        end
    end

    return nil
end

---@param characterGuid string
---@param offhand boolean
---@return table|nil
local function GetEquippedRangedWeapon(characterGuid, offhand)
    local inventory = GetEquipmentInventory(characterGuid)
    if not inventory or not inventory.InventoryContainer or not inventory.InventoryContainer.Items then
        return nil
    end

    local slot = offhand and EquipmentSlotOffhandRangedWeapon or EquipmentSlotRangedWeapon
    local itemEntry = inventory.InventoryContainer.Items[slot]

    if itemEntry and itemEntry.Item then
        return itemEntry.Item
    end

    itemEntry = inventory.InventoryContainer.Items[EquipmentSlotRangedWeapon]
    if itemEntry and itemEntry.Item then
        return itemEntry.Item
    end

    return nil
end

---@param entity table|nil
---@return string
local function GetEntityStatsId(entity)
    if not entity then
        return ""
    end

    local ok, statsId = pcall(function()
        return entity.Data.StatsId
    end)

    if ok then
        local statsIdText = NormalizeStatText(statsId)
        if statsIdText ~= "" then
            return statsIdText
        end
    end

    ok, statsId = pcall(function()
        return entity.ServerItem.Stats
    end)

    if ok then
        local statsIdText = NormalizeStatText(statsId)
        if statsIdText ~= "" then
            return statsIdText
        end
    end

    return ""
end

---@param entity table|nil
---@return table|nil, string
local function GetEntityStatsObject(entity)
    local statsId = GetEntityStatsId(entity)

    if statsId == "" then
        return nil, ""
    end

    local ok, stats = pcall(Ext.Stats.Get, statsId)
    if ok and stats then
        return stats, statsId
    end

    return nil, statsId
end

---@param boostsText string
---@return integer
local function ExtractWeaponEnchantment(boostsText)
    boostsText = NormalizeStatText(boostsText)
    local enchantment = 0

    for value in boostsText:gmatch("WeaponEnchantment%(%s*([%-]?%d+)%s*%)") do
        local enchantmentValue = tonumber(value)
        if enchantmentValue and enchantmentValue > enchantment then
            enchantment = enchantmentValue
        end
    end

    return enchantment
end

---@param boostsText string
---@param damageParts table[]
local function AppendUnconditionalWeaponDamageBoosts(boostsText, damageParts)
    boostsText = NormalizeStatText(boostsText)

    for segment in boostsText:gmatch("[^;]+") do
        local trimmed = segment:match("^%s*(.-)%s*$")
        local dice, damageType = trimmed:match("^WeaponDamage%(%s*([%ddD%+%-]+)%s*,%s*([%w_]+)")

        if dice and damageType then
            table.insert(damageParts, {
                Amount = math.max(1, RollDiceString(dice)),
                DamageType = damageType
            })
        end
    end
end

---@param weapon table|nil
---@param damageParts table[]
local function AppendCoatingDamage(weapon, damageParts)
    if not weapon then
        return
    end

    for statusId, damageData in pairs(BlindShotCoatingDamage) do
        if GetEntityStatus(weapon, statusId) then
            table.insert(damageParts, {
                Amount = math.max(1, RollDiceString(damageData.Dice)),
                DamageType = damageData.DamageType
            })
        end
    end
end

---@param characterGuid string
---@return string
local function GetRangedAttackAbility(characterGuid)
    local character = Ext.Entity.Get(characterGuid)

    if character and character.Stats and character.Stats.RangedAttackAbility then
        local ability = character.Stats.RangedAttackAbility

        if type(ability) == "string" and ability ~= "" then
            return ability
        end

        if AbilityIdNames[tonumber(ability)] then
            return AbilityIdNames[tonumber(ability)]
        end
    end

    return "Dexterity"
end

---@param characterGuid string
---@param abilityName string
---@return integer
local function GetAbilityModifier(characterGuid, abilityName)
    local ok, abilityScore = pcall(Osi.GetAbility, characterGuid, abilityName)

    if ok and tonumber(abilityScore) then
        return math.floor((tonumber(abilityScore) - 10) / 2)
    end

    local character = Ext.Entity.Get(characterGuid)
    local abilityIndex = AbilityStatIndexes[abilityName]

    if character and character.Stats and character.Stats.AbilityModifiers and abilityIndex then
        local abilityModifier = character.Stats.AbilityModifiers[abilityIndex]
        if tonumber(abilityModifier) then
            return tonumber(abilityModifier)
        end
    end

    return 0
end

---@param characterGuid string
---@return integer
local function GetProficiencyBonus(characterGuid)
    local character = Ext.Entity.Get(characterGuid)

    if character and character.Stats and tonumber(character.Stats.ProficiencyBonus) then
        return tonumber(character.Stats.ProficiencyBonus)
    end

    return 2
end

---@param spell table|nil
---@return string|nil
local function GetSpellExplicitRangedDamageType(spell)
    local spellSuccess = GetSpellFieldRecursive(spell, "SpellSuccess")
    local damageType = spellSuccess:match("DealDamage%([^;]-MainRangedWeapon[^;]-,%s*([%w_]+)")
        or spellSuccess:match("DealDamage%([^;]-OffhandRangedWeapon[^;]-,%s*([%w_]+)")

    if damageType and damageType ~= "MainRangedWeaponDamageType" and damageType ~= "OffhandRangedWeaponDamageType" then
        return damageType
    end

    return nil
end

---@param spell table|nil
---@return boolean
local function SpellUsesOffhandRangedWeapon(spell)
    local combined = GetSpellFieldRecursive(spell, "SpellProperties") .. ";" .. GetSpellFieldRecursive(spell, "SpellSuccess")

    return string.find(combined, "OffhandRangedWeapon", 1, true) ~= nil
        and string.find(combined, "MainRangedWeapon", 1, true) == nil
end

---@param spellName string
---@return boolean
local function IsBlindShotSpell(spellName)
    if not spellName or spellName == "" then
        return false
    end

    local spell = Ext.Stats.Get(spellName)
    if not spell or SpellHasFlag(spell, "IsTrap") then
        return false
    end

    local spellType = GetSpellFieldRecursive(spell, "SpellType")
    if spellType ~= "Projectile" then
        return false
    end

    local targetFloor = GetSpellFieldRecursive(spell, "TargetFloor")
    if targetFloor == "" or targetFloor == "0" then
        return false
    end

    local spellRoll = GetSpellFieldRecursive(spell, "SpellRoll")
    if not StringContainsAny(spellRoll, {"RangedWeaponAttack", "RangedOffHandWeaponAttack"}) then
        return false
    end

    local combinedDamage = GetSpellFieldRecursive(spell, "SpellProperties") .. ";" .. GetSpellFieldRecursive(spell, "SpellSuccess")
    if StringContainsAny(combinedDamage, BlindShotAoEPatterns) then
        return false
    end

    return StringContainsAny(combinedDamage, BlindShotWeaponDamagePatterns)
end

---@param casterGuid string
---@param spellName string
---@return table|nil
local function BuildBlindShotDamage(casterGuid, spellName)
    local spell = Ext.Stats.Get(spellName)
    local weapon = GetEquippedRangedWeapon(casterGuid, SpellUsesOffhandRangedWeapon(spell))
    local weaponStats = GetEntityStatsObject(weapon)
    local damageDice = GetStatField(weaponStats, "Damage")
    local damageType = GetSpellExplicitRangedDamageType(spell) or GetStatField(weaponStats, "Damage Type")

    if damageDice == "" then
        damageDice = "1d6"
    end

    if damageType == "" then
        damageType = "Piercing"
    end

    local boosts = GetStatField(weaponStats, "Boosts") .. ";" .. GetStatField(weaponStats, "DefaultBoosts")
    local enchantment = ExtractWeaponEnchantment(boosts)
    local abilityName = GetRangedAttackAbility(casterGuid)
    local abilityModifier = GetAbilityModifier(casterGuid, abilityName)
    local archeryBonus = CharacterHasPassive(casterGuid, "FightingStyle_Archery") and 2 or 0
    local damageParts = {
        {
            Amount = math.max(1, RollDiceString(damageDice) + abilityModifier + enchantment),
            DamageType = damageType
        }
    }

    AppendUnconditionalWeaponDamageBoosts(boosts, damageParts)
    AppendCoatingDamage(weapon, damageParts)

    return {
        AttackBonus = abilityModifier + GetProficiencyBonus(casterGuid) + enchantment + archeryBonus,
        DamageParts = damageParts
    }
end

---@param targetGuid string
---@return integer
local function GetTargetAC(targetGuid)
    local target = Ext.Entity.Get(targetGuid)

    if target and target.Resistances and tonumber(target.Resistances.AC) then
        return tonumber(target.Resistances.AC)
    end

    if target and target.ArmorClassBoost then
        if tonumber(target.ArmorClassBoost.AC) then
            return tonumber(target.ArmorClassBoost.AC)
        end

        if tonumber(target.ArmorClassBoost.ArmorClass) then
            return tonumber(target.ArmorClassBoost.ArmorClass)
        end
    end

    return BlindShotFallbackAC
end

---@param characterGuid string
---@return boolean
local function HasDarknessObscurityStatus(characterGuid)
    return GetEntityStatus(characterGuid, "DARKNESS_STATUS") ~= nil
        or GetEntityStatus(characterGuid, "BLINDED_DARKNESS") ~= nil
end

---@param characterGuid string
---@return boolean
local function HasCloudObscurityStatus(characterGuid)
    return GetEntityStatus(characterGuid, "HEAVILY_OBSCURED_STATUS") ~= nil
end

---@param characterGuid string
---@return boolean
local function IsCharacterInsideActiveDarkness(characterGuid)
    local characterX, characterY, characterZ = GetWorldTranslate(characterGuid)

    if not characterX or not characterY or not characterZ then
        return false
    end

    for objectGuid, data in pairs(DarknessParents) do
        if data and data.Active and data.Type == "Darkness" then
            local auraX, auraY, auraZ = GetWorldTranslate(objectGuid)
            local distance = CalculateDistance(characterX, characterY, characterZ, auraX, auraY, auraZ)

            if distance and distance <= data.Radius then
                return true
            end
        end
    end

    return false
end

---@param characterGuid string
---@return boolean
local function IsDeadCharacter(characterGuid)
    local ok, isDead = pcall(Osi.IsDead, characterGuid)

    if ok and tonumber(isDead) == 1 then
        return true
    end

    return GetEntityStatus(characterGuid, "DEAD") ~= nil
end

---@param casterGuid string
---@param targetGuid string
---@return boolean
local function WouldDirectTargetBeSightBlocked(casterGuid, targetGuid)
    local targetX, targetY, targetZ = GetWorldTranslate(targetGuid)
    local casterX, casterY, casterZ = GetWorldTranslate(casterGuid)

    if not targetX or not targetY or not targetZ or not casterX or not casterY or not casterZ then
        return false
    end

    local blocked = IsSightPathBlocked(casterGuid, targetGuid)
    if blocked then
        return true
    end

    if CharacterHasImmunity(casterGuid, "SG_Blinded")
        or IsWithinBlindRange(casterX, casterY, casterZ, targetX, targetY, targetZ)
    then
        return false
    end

    local darknessObscured = HasDarknessObscurityStatus(casterGuid)
        or HasDarknessObscurityStatus(targetGuid)
        or IsCharacterInsideActiveDarkness(casterGuid)
        or IsCharacterInsideActiveDarkness(targetGuid)
    if darknessObscured then
        return not CasterCanSee(casterGuid, "Darkness", targetX, targetY, targetZ)
    end

    return HasCloudObscurityStatus(casterGuid) or HasCloudObscurityStatus(targetGuid)
end

---@param casterGuid string
---@param x number
---@param y number
---@param z number
---@return string|nil
local function FindBlindShotTarget(casterGuid, x, y, z)
    local entities = Ext.Entity.GetAllEntitiesWithComponent("ServerCharacter") or {}
    local closestTarget = nil
    local closestDistance = BlindShotRadius + 0.001

    for _, entity in pairs(entities) do
        local targetGuid = GetShortGuid(tostring(Ext.Entity.HandleToUuid(entity)))

        if targetGuid
            and targetGuid ~= casterGuid
            and IsCharacterTarget(targetGuid)
            and not IsDeadCharacter(targetGuid)
        then
            local targetX, targetY, targetZ = GetWorldTranslate(targetGuid)
            local targetDistance = CalculateDistance(x, y, z, targetX, targetY, targetZ)

            if targetDistance
                and targetDistance <= BlindShotRadius
                and targetDistance < closestDistance
                and WouldDirectTargetBeSightBlocked(casterGuid, targetGuid)
            then
                closestTarget = targetGuid
                closestDistance = targetDistance
            end
        end
    end

    return closestTarget
end

---@param casterGuid string
---@param targetGuid string
---@param blindShotData table
---@return boolean, integer, integer, integer
local function RollBlindShotHit(casterGuid, targetGuid, blindShotData)
    local firstRoll = RollDie(20)
    local secondRoll = RollDie(20)
    local attackRoll = math.min(firstRoll, secondRoll)
    local totalRoll = attackRoll + blindShotData.AttackBonus
    local targetAC = GetTargetAC(targetGuid)

    if attackRoll == 1 then
        return false, attackRoll, totalRoll, targetAC
    end

    if attackRoll == 20 then
        return true, attackRoll, totalRoll, targetAC
    end

    return totalRoll >= targetAC, attackRoll, totalRoll, targetAC
end

---@param casterGuid string
---@param targetGuid string
---@param blindShotData table
local function ApplyBlindShotDamage(casterGuid, targetGuid, blindShotData)
    for _, damagePart in ipairs(blindShotData.DamageParts) do
        if damagePart.Amount and damagePart.Amount > 0 and damagePart.DamageType and damagePart.DamageType ~= "" then
            pcall(Osi.ApplyDamage, targetGuid, damagePart.Amount, damagePart.DamageType, NullGuid)
            Log("Applied blind shot damage: %s %s to %s from %s", damagePart.Amount, damagePart.DamageType, targetGuid, casterGuid)
        end
    end
end

---@param casterGuid string
---@param x number
---@param y number
---@param z number
---@param spellName string
local function TryBlindShot(casterGuid, x, y, z, spellName)
    casterGuid = GetShortGuid(casterGuid)

    if not casterGuid or not IsBlindShotSpell(spellName) then
        return
    end

    x = tonumber(x)
    y = tonumber(y)
    z = tonumber(z)

    if not x or not y or not z then
        return
    end

    local targetGuid = FindBlindShotTarget(casterGuid, x, y, z)
    if not targetGuid then
        return
    end

    local blindShotData = BuildBlindShotDamage(casterGuid, spellName)
    if not blindShotData then
        return
    end

    local hit, attackRoll, totalRoll, targetAC = RollBlindShotHit(casterGuid, targetGuid, blindShotData)
    if hit then
        ApplyBlindShotDamage(casterGuid, targetGuid, blindShotData)
        Log("Blind shot hit: %s rolled %s (%s total) vs AC %s on %s", casterGuid, attackRoll, totalRoll, targetAC, targetGuid)
    else
        Log("Blind shot missed: %s rolled %s (%s total) vs AC %s on %s", casterGuid, attackRoll, totalRoll, targetAC, targetGuid)
    end
end

---@param spell string
---@return boolean
local function ShouldBlockTargetSpell(spell)
    if CheckTargetDarknessIgnore and CheckTargetDarknessIgnore[spell] then
        return false
    end

    -- If the engine reports a concrete target entity, treat it as sight-gated.
    -- Floor targeting is handled separately by UsingSpellAtPosition.
    return true
end

---@param targetGuid string|nil
---@return boolean
IsCharacterTarget = function(targetGuid)
    if not targetGuid or targetGuid == "" then
        return false
    end

    local entity = Ext.Entity.Get(targetGuid)
    return entity ~= nil and entity.ServerCharacter ~= nil
end

---@param pointX number
---@param pointY number
---@param pointZ number
---@param centerX number
---@param centerY number
---@param centerZ number
---@param radius number
---@return boolean
local function IsPointInsideAura(pointX, pointY, pointZ, centerX, centerY, centerZ, radius)
    local distance = CalculateDistance(pointX, pointY, pointZ, centerX, centerY, centerZ)
    return distance ~= nil and distance < radius
end

---@param pointX number
---@param pointY number
---@param pointZ number
---@param targetX number
---@param targetY number
---@param targetZ number
---@return boolean
IsWithinBlindRange = function(pointX, pointY, pointZ, targetX, targetY, targetZ)
    local distance = CalculateDistance(pointX, pointY, pointZ, targetX, targetY, targetZ)
    return distance ~= nil and distance <= BlindSightDistance
end

---@param surfaceName string|nil
---@return boolean
local function IsSightBlockingCloudSurface(surfaceName)
    return surfaceName ~= nil
        and surfaceName ~= ""
        and string.find(surfaceName, "FogCloud", 1, true) ~= nil
end

---@param probeGuid string|nil
local function DeleteSurfaceProbe(probeGuid)
    if probeGuid and probeGuid ~= "" then
        pcall(Osi.RequestDelete, probeGuid)
    end
end

---@param casterGuid string
---@param targetGuid string
---@return boolean
local function IsSightPathBlockedByCloudSurface(casterGuid, targetGuid)
    if GetEntityStatus(casterGuid, "HEAVILY_OBSCURED_STATUS")
        or GetEntityStatus(casterGuid, "DARKNESS_STATUS")
        or GetEntityStatus(targetGuid, "HEAVILY_OBSCURED_STATUS")
        or GetEntityStatus(targetGuid, "DARKNESS_STATUS")
    then
        return false
    end

    local casterX, casterY, casterZ = GetWorldTranslate(casterGuid)
    local targetX, targetY, targetZ = GetWorldTranslate(targetGuid)

    if not casterX or not casterY or not casterZ or not targetX or not targetY or not targetZ then
        return false
    end

    local pathDistance = CalculateDistance(casterX, casterY, casterZ, targetX, targetY, targetZ)

    if not pathDistance or pathDistance <= BlindSightDistance then
        return false
    end

    local sampleCount = math.max(2, math.min(12, math.ceil(pathDistance / 1.5)))
    local createOk, probeGuid = pcall(Osi.CreateAt, SurfaceProbeTemplate, casterX, casterY, casterZ, 1, 0, "")

    if not createOk or not probeGuid or probeGuid == "" then
        Log("Failed to create fog cloud probe")
        return false
    end

    for sampleIndex = 1, sampleCount - 1 do
        local progress = sampleIndex / sampleCount
        local sampleX = casterX + (targetX - casterX) * progress
        local sampleY = casterY + (targetY - casterY) * progress
        local sampleZ = casterZ + (targetZ - casterZ) * progress

        local teleportOk = pcall(Osi.TeleportToPosition, probeGuid, sampleX, sampleY, sampleZ, "", 0, 0, 0, 0, 1)
        if teleportOk then
            local surfaceOk, surfaceName = pcall(Osi.GetSurfaceCloudAt, probeGuid)
            if surfaceOk and IsSightBlockingCloudSurface(surfaceName) then
                DeleteSurfaceProbe(probeGuid)
                return true
            end
        end
    end

    DeleteSurfaceProbe(probeGuid)
    return false
end

---@param pointX number
---@param pointY number
---@param pointZ number
---@param targetX number
---@param targetY number
---@param targetZ number
---@param centerX number
---@param centerY number
---@param centerZ number
---@param radius number
---@return boolean
local function DoesSightPathIntersectAura(pointX, pointY, pointZ, targetX, targetY, targetZ, centerX, centerY, centerZ, radius)
    local deltaX = targetX - pointX
    local deltaY = targetY - pointY
    local deltaZ = targetZ - pointZ
    local segmentLengthSquared = deltaX * deltaX + deltaY * deltaY + deltaZ * deltaZ

    if segmentLengthSquared == 0 then
        local pointDistance = CalculateDistance(pointX, pointY, pointZ, centerX, centerY, centerZ)
        return pointDistance ~= nil and pointDistance <= radius
    end

    local projection = ((centerX - pointX) * deltaX + (centerY - pointY) * deltaY + (centerZ - pointZ) * deltaZ)
        / segmentLengthSquared

    if projection < 0 then
        projection = 0
    elseif projection > 1 then
        projection = 1
    end

    local closestX = pointX + projection * deltaX
    local closestY = pointY + projection * deltaY
    local closestZ = pointZ + projection * deltaZ
    local closestDistance = CalculateDistance(closestX, closestY, closestZ, centerX, centerY, centerZ)

    return closestDistance ~= nil and closestDistance <= radius
end

---@param casterGuid string
---@param casterX number
---@param casterY number
---@param casterZ number
---@param targetX number
---@param targetY number
---@param targetZ number
---@param auraX number
---@param auraY number
---@param auraZ number
---@param data table
---@return boolean
local function CanTargetThroughAura(casterGuid, casterX, casterY, casterZ, targetX, targetY, targetZ, auraX, auraY, auraZ, data)
    if CasterCanSee(casterGuid, data.Type, targetX, targetY, targetZ) then
        return true
    end

    if IsWithinBlindRange(casterX, casterY, casterZ, targetX, targetY, targetZ)
        and (IsPointInsideAura(casterX, casterY, casterZ, auraX, auraY, auraZ, data.Radius)
            or IsPointInsideAura(targetX, targetY, targetZ, auraX, auraY, auraZ, data.Radius))
    then
        return true
    end

    return false
end

---@param casterGuid string
---@param targetX number
---@param targetY number
---@param targetZ number
---@return boolean, string|nil
local function IsSightPathBlockedToPosition(casterGuid, targetX, targetY, targetZ)
    local casterX, casterY, casterZ = GetWorldTranslate(casterGuid)

    if not casterX or not casterY or not casterZ or not targetX or not targetY or not targetZ then
        return false, nil
    end

    for objectGuid, data in pairs(DarknessParents) do
        if data and data.Active then
            local auraX, auraY, auraZ = GetWorldTranslate(objectGuid)

            if auraX and auraY and auraZ
                and DoesSightPathIntersectAura(casterX, casterY, casterZ, targetX, targetY, targetZ, auraX, auraY, auraZ, data.Radius)
                and not CanTargetThroughAura(casterGuid, casterX, casterY, casterZ, targetX, targetY, targetZ, auraX, auraY, auraZ, data)
            then
                return true, data.Type
            end
        end
    end

    return false, nil
end

---@param casterGuid string
---@param targetGuid string
---@return boolean, string|nil
IsSightPathBlocked = function(casterGuid, targetGuid)
    local targetX, targetY, targetZ = GetWorldTranslate(targetGuid)

    if not targetX or not targetY or not targetZ then
        return false, nil
    end

    local blocked, blockType = IsSightPathBlockedToPosition(casterGuid, targetX, targetY, targetZ)

    if blocked then
        return blocked, blockType
    end

    if IsSightPathBlockedByCloudSurface(casterGuid, targetGuid) then
        return true, "FogCloud"
    end

    return false, nil
end

---@param summonGuid string
---@return string|nil
local function GetSummonOwnerGuid(summonGuid)
    local ownerOk, ownerGuid = pcall(Osi.CharacterGetOwner, summonGuid)

    if ownerOk and ownerGuid and ownerGuid ~= "" then
        return GetShortGuid(ownerGuid)
    end

    return nil
end

---@param summonGuid string
local function DeleteSightBlockedMindClawSummon(summonGuid)
    if not summonGuid or summonGuid == "" then
        return
    end

    local ownerGuid = GetSummonOwnerGuid(summonGuid)

    if not ownerGuid then
        return
    end

    if IsDarknessBlinded(ownerGuid) then
        pcall(Osi.RequestDeleteTemporary, summonGuid)
        Log("Deleted Mind-Claw summon from obscured owner: %s", summonGuid)
        return
    end

    local summonX, summonY, summonZ = GetWorldTranslate(summonGuid)

    if not summonX or not summonY or not summonZ then
        return
    end

    local blocked = IsSightPathBlockedToPosition(ownerGuid, summonX, summonY, summonZ)

    if blocked then
        pcall(Osi.RequestDeleteTemporary, summonGuid)
        Log("Deleted sight-blocked Mind-Claw summon: %s", summonGuid)
    end
end

---@param templateGuid string
---@param objectGuid string
function OnTemplateAddedTo(templateGuid, objectGuid)
    local templateId = GetShortGuid(templateGuid)

    if templateId and MindClawSummonTemplates[templateId] then
        local objectId = GetShortGuid(objectGuid)
        SetTimer(50, DeleteSightBlockedMindClawSummon, objectId)
        SetTimer(250, DeleteSightBlockedMindClawSummon, objectId)
        SetTimer(750, DeleteSightBlockedMindClawSummon, objectId)
    end
end

--- Check if caster can see at a distance of the target
---@alias SightCheckType "Darkness" | "Hadar"
---@param casterGuid string
---@param checkType SightCheckType
---@param targetX number
---@param targetY number
---@param targetZ number
---@return boolean
CasterCanSee = function(casterGuid, checkType, targetX, targetY, targetZ)
    if casterGuid ~= nil then
        -- Check if caster has an ability to see in magical darkness
        -- Set max sight distance depending on the source
        local sightDistance

        -- Always allow casting spells with blind immunity
        -- Changed from "Blindsight" for item support
        if CharacterHasImmunity(casterGuid, "SG_Blinded") then
            return true
        end

        -- Check each ability in reverse order of sight distance
        -- Truesight and Devil's Sight only allow seeing in magical darkness, not HoH
        if checkType == "Darkness" then
            if GetEntityStatus(casterGuid, "TRUESIGHT") then
                sightDistance = 36.5
            elseif CharacterHasPassive(casterGuid, "EYES_OF_THE_DARK") then
                sightDistance = 36
            elseif GetEntityStatus(casterGuid, "EYESOFTHEDARK_DARKNESS") then
                sightDistance = 25
            elseif CharacterHasPassive(casterGuid, "DevilsSight") or CharacterHasPassive(casterGuid, "SlayersEyes") then
                sightDistance = 24
            elseif CharacterHasPassive(casterGuid, "DARK_ONES_EYE") or GetEntityStatus(casterGuid, "DARK_ONES_EYE_ALLY") then
                sightDistance = 12
            end
        end

        -- Blind Fighting gives Blindsight up to 10ft/3m
        -- Only check if creature doesn't have a better ability
        if not sightDistance and CharacterHasPassive(casterGuid, "FightingStyle_BlindFighting") then
            sightDistance = 3
        elseif not sightDistance then
            return false
        end

        -- Calculate distance between spell target location and the caster
        local casterX, casterY, casterZ = GetWorldTranslate(casterGuid)

        if casterX and casterY and casterZ then
            local castDistance = CalculateDistance(casterX, casterY, casterZ, targetX, targetY, targetZ)

            if castDistance then
                if castDistance <= sightDistance then
                    return true
                end
            else
                Log("Failed to calculate sight distance for %s.", casterGuid)
            end
        else
            Log("Failed to get world translate for: %s.", casterGuid)
        end
    end

    return false
end

--- Restore character control after cancelling spell
---@param casterGuid string
local function UnfreezeCaster(casterGuid)
    if casterGuid ~= nil then
        Osi.Unfreeze(casterGuid)
    end
end

---@param casterGuid string
local function CancelSightBlockedCast(casterGuid)
    Osi.ApplyStatus(casterGuid, "CAST_INDARKNESS_FAILED", 0, 1)
    Osi.Freeze(casterGuid)
    SetTimer(100, UnfreezeCaster, casterGuid)
end

-- Check if a spell that targets an entity is cast through Darkness
function OnUsingSpellOnTarget(casterGuid, targetGuid, spell)
    if casterGuid ~= nil and IsCharacterTarget(targetGuid) and ShouldBlockTargetSpell(spell) then
        local blocked = IsSightPathBlocked(casterGuid, targetGuid)

        if blocked then
            CancelSightBlockedCast(casterGuid)
            return
        end
    end
end

-- Position casts are allowed through Darkness. Character targets are blocked by
-- OnUsingSpellOnTarget, but floor, object, and throw-position targeting must remain usable.
function OnUsingSpellAtPosition(casterGuid, x, y, z, spell)
    TryBlindShot(casterGuid, x, y, z, spell)
end

function ClearOutdatedDarkness()
    local entities = Ext.Entity.GetAllEntitiesWithComponent("StatusContainer")
    local outdatedDarkness = {}

    for _, entity in pairs(entities) do
        local entityGuid = Ext.Entity.HandleToUuid(entity)

        if entityGuid == nil then
            Log("Failed to get entity guid")
            return
        end

        if GetEntityStatus(entityGuid, "DARKNESS") and DarknessParents[entityGuid] == nil then
            local character = GetWeaponWielderGuid(entityGuid)

            if character then
                local characterWeapons = GetAllCharacterWeaponGuids(character)
                local darknessValid = false

                for weapon, _ in pairs(characterWeapons) do
                    if DarknessParents[weapon] and DarknessParents[weapon].Active == true then
                        darknessValid = true
                        break
                    end
                end

                if darknessValid == false then
                    -- Remove Darkness status from the entity if it doesn't have a valid Darkness parent
                    Osi.RemoveStatus(entityGuid, "DARKNESS")
                    Log("Removed DARKNESS from entity: %s", entityGuid)
                end
            else
                -- If not a weapon or no character found, remove the status
                Osi.RemoveStatus(entityGuid, "DARKNESS")
                Log("Removed orphaned DARKNESS from entity: %s", entityGuid)
            end
        end
    end

    for darknessGuid, data in pairs(DarknessParents) do
        -- Check if the entity still exists
        if Ext.Entity.Get(darknessGuid) == nil then
            table.insert(outdatedDarkness, darknessGuid)
        elseif data.Darkness == "DARKNESS_TECHNICAL" or (data.Darkness and Ext.Stats.Get(data.Darkness) and Ext.Stats.Get(data.Darkness).Using == "DARKNESS_TECHNICAL") then
            -- For technical darkness, also check if the status still exists
            if GetEntityStatus(darknessGuid, "DARKNESS_TECHNICAL") == nil then
                table.insert(outdatedDarkness, darknessGuid)
            end
        end
    end

    for _, darknessGuid in ipairs(outdatedDarkness) do
        DarknessParents[darknessGuid] = nil
        Log("Removed outdated Darkness parent: %s", darknessGuid)
    end

    SavePersistence()
end

function OnSessionLoaded()
    Log("SESSION LOADED - SERVER")
    LoadPersistence()
    LoadDarknessPlaceSpells()
end

-- Credit: Zerd (https://www.nexusmods.com/baldursgate3/mods/1329)
-- For defining recursive checks that find spells related to root
---Recursively check and add interrupts to a table
---@param interruptsIn table
---@param spellGroup table
---@return boolean
local function AddInterruptsToTable(interruptsIn, interrupt, spellGroup)
    if not interrupt or spellGroup[interrupt.Name] or not interrupt.Name then
        return false
    end

    -- Check if the interrupt is directly in the table or matches the criteria for a relevant interrupt
    spellGroup[interrupt.Name] = true
    if interruptsIn[interrupt.Name] then
        return true
    end

    -- Check recursively if this interrupt uses another interrupt as a base (Using attribute)
    if interrupt.Using and interrupt.Using ~= "" then
        local usingInterrupt = Ext.Stats.Get(interrupt.Using)
        if usingInterrupt and usingInterrupt.Name ~= interrupt.Name then
            if AddInterruptsToTable(interruptsIn, usingInterrupt, spellGroup) then
                return true
            end
        end
    end

    return false
end

---Recursively add an interrupt and its parent interrupts.
---@param interrupt StatEntryInterruptData|nil
---@param spellGroup table
---@param interruptTableOut table
---@return boolean
local function AddInterruptChainToTable(interrupt, spellGroup, interruptTableOut)
    if not interrupt or not interrupt.Name or spellGroup[interrupt.Name] then
        return false
    end

    spellGroup[interrupt.Name] = true
    interruptTableOut[interrupt.Name] = true

    if interrupt.Using and interrupt.Using ~= "" then
        local usingInterrupt = Ext.Stats.Get(interrupt.Using)
        if usingInterrupt and usingInterrupt.Name ~= interrupt.Name then
            AddInterruptChainToTable(usingInterrupt, spellGroup, interruptTableOut)
        end
    end

    return true
end

---Recursively check related spells and add all that share a root of a spell from our list
---@param spellTableIn table
---@param spellTableIgnore table
---@param spellGroup table -- Pass empty table to group related spells
---@param spellTableOut table
---@return boolean
local function AddSpellsToTable(spellTableIn, spellTableIgnore, spell, spellGroup, spellTableOut)
    if not spell or spellTableIgnore[spell.Name] then
        return false
    end

    if spellTableIn[spell.Name] then
        spellTableOut[spell.Name] = true
        return true
    end

    local hasFlags, spellFlags = pcall(function()
        return spell.SpellFlags
    end)

    if hasFlags and spellFlags then
        for _, v in pairs(spellFlags) do
            if v == "IsTrap" then
                return false
            end
        end
    end

    -- Avoid infinite loops for spells in the same group
    if spellGroup[spell.Name] then
        return false
    end

    spellGroup[spell.Name] = true

    -- Recursively check and add all required interupt spells
    if spell.InterruptPrototype and spell.InterruptPrototype ~= "" then
        local interrupt = Ext.Stats.Get(spell.InterruptPrototype)
        if interrupt and interrupt.Name ~= spell.Name and DarknessInterrupts then
            if AddInterruptsToTable(CheckInterruptDarkness, interrupt, spellGroup) then
                DarknessInterrupts[interrupt.Name] = true
                return true
            end
        end
    end

    if spell.RootSpellID and spell.RootSpellID ~= "" then
        local rootSpell = Ext.Stats.Get(spell.RootSpellID)
        if rootSpell and AddSpellsToTable(spellTableIn, spellTableIgnore, rootSpell, spellGroup, spellTableOut) then
            spellTableOut[spell.Name] = true
            return true
        end
    end

    if spell.SpellContainerID and spell.SpellContainerID ~= "" then
        local spellContainer = Ext.Stats.Get(spell.SpellContainerID)
        if spellContainer and AddSpellsToTable(spellTableIn, spellTableIgnore, spellContainer, spellGroup, spellTableOut) then
            spellTableOut[spell.Name] = true
            return true
        end
    end

    if spell.Using and spell.Using ~= "" then
        local usingSpell = Ext.Stats.Get(spell.Using)
        if usingSpell and AddSpellsToTable(spellTableIn, spellTableIgnore, usingSpell, spellGroup, spellTableOut) then
            spellTableOut[spell.Name] = true
            return true
        end
    end

    return false
end

---Add conditions to spells collected in tables
---@alias ConditionSpellType "spell" | "interrupt"
---@param spellTable table -- Table of spells to patch
---@param spellType ConditionSpellType
---@param conditions string -- Conditions and vars
local function AddSpellConditions(spellTable, spellType, conditions)
    for spellIn, v in pairs(spellTable) do
        local spell = Ext.Stats.Get(spellIn)
        if spell then
            local conditionsType
            if spellType == "interrupt" then
                conditionsType = "Conditions"
            elseif spell.SpellType == "Throw" then
                conditionsType = "ThrowableTargetConditions"
            else
                conditionsType = "TargetConditions"
            end

            local existingConditions = spell[conditionsType] or ""

            if not string.find(existingConditions, conditions, 1, true) then
                local originalConditions = ""

                if existingConditions ~= "" then
                    originalConditions = "(" .. existingConditions:gsub(";", "") .. ") and "
                end

                spell[conditionsType] = originalConditions .. "(" .. conditions .. ")"
            end
        end
    end
end

Ext.Events.StatsLoaded:Subscribe(function()
    Log("STATS LOADED - CLIENT")

    -- Init tables that will be populated with spells we need to patch
    DarknessPlaceSpells = {}
    DarknessTargetSpells = {}
    DarknessInterrupts = {}

    for interruptName, _ in pairs(CheckInterruptDarkness) do
        DarknessInterrupts[interruptName] = true
    end

    -- Recursively check all spells against our spell tables
    for _, name in pairs(Ext.Stats.GetStats("SpellData")) do
        local spell = Ext.Stats.Get(name)
        AddSpellsToTable(CheckTargetDarkness, CheckTargetDarknessIgnore, spell, {}, DarknessTargetSpells)
        AddSpellsToTable(CheckPlaceDarkness, CheckTargetDarknessIgnore, spell, {}, DarknessPlaceSpells)

        local supportsEntityTargeting = TD_SpellSupportsEntityTargeting(spell)
        local supportsFloorTargeting = TD_SpellSupportsFloorTargeting(spell)

        if supportsEntityTargeting then
            DarknessTargetSpells[name] = true
        end

        if supportsFloorTargeting then
            DarknessPlaceSpells[name] = true
        end

        if supportsEntityTargeting
            and spell
            and spell.InterruptPrototype
            and spell.InterruptPrototype ~= ""
        then
            local interrupt = Ext.Stats.Get(spell.InterruptPrototype)
            if interrupt and interrupt.Name ~= spell.Name then
                AddInterruptChainToTable(interrupt, {}, DarknessInterrupts)
            end
        end
    end

    -- Add conditions to collected spells
    AddSpellConditions(DarknessTargetSpells, "spell", "Item() or TD_SpellCastingInDarkness(context.Target, context.Source)")
    AddSpellConditions(DarknessInterrupts, "interrupt", "TD_SpellCastingInDarkness(context.Source, context.Observer)")
    -- Do not add a Darkness sight condition to place/floor spells. Direct character targets are
    -- blocked above, but ground, object, and throw-position targeting should remain available.

    local placeCount = 0
    for _ in pairs(DarknessPlaceSpells) do
        placeCount = placeCount + 1
    end

    local targetCount = 0
    for _ in pairs(DarknessTargetSpells) do
        targetCount = targetCount + 1
    end

    local interruptCount = 0
    for _ in pairs(DarknessInterrupts) do
        interruptCount = interruptCount + 1
    end

    Log("SPELLS: collected %s target, %s place, %s interrupts", targetCount, placeCount, interruptCount)

    -- Persist the detected place/floor spells for diagnostics and future compatibility.
    -- Darkness should not block position targeting; only direct character targets are blocked.
    SaveDarknessPlaceSpells(DarknessPlaceSpells)
end)

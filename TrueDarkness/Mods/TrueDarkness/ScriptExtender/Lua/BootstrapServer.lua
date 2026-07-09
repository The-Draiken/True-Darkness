Ext.Require("Shared/_DarknessModUtils.lua")
-- Load the spell visibility patches on the server so AI and cast validation
-- obey the same obscured targeting rules as the local client.
Ext.Require("Client/_DarknessSpellLists.lua")
Ext.Require("Client/DarknessSpellConditions.lua")
Ext.Require("Server/_DarknessGameplayUtils.lua")
Ext.Require("Server/_DarknessListeners.lua")
Ext.Require("Server/DarknessController.lua")

-- Requires DebuggingEnabled in _DarknessUtils.lua
Ext.Events.ResetCompleted:Subscribe(ReloadStats)

-- ModVars
Ext.Vars.RegisterModVariable(ModuleUUID, "DarknessParents", {
    Server = true
})

Ext.Vars.RegisterModVariable(ModuleUUID, "HadarParents", {
    Server = true
})

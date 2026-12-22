-- luacheck settings (https://luacheck.readthedocs.io). WoW runs Lua 5.1.
-- A name missing from these lists is reported: a typo, a forgotten "local",
-- or a game function used for the first time (then add it below).
std = "lua51"
max_line_length = 140
exclude_files = { "tests" }
ignore = { "212" } -- unused arguments: the game decides what callbacks get

-- Names the addon creates: saved settings, key bindings, slash commands.
globals = {
  "BINDING_HEADER_EKOTURNIN", "BINDING_NAME_EKOTURNIN_INTERACT", "EkoTurnInDB",
  "EkoTurnIn_OnBinding", "SLASH_EKOTURNIN1", "SlashCmdList",
}

-- What it uses from the game.
read_globals = {
  "AcceptQuest", "C_Container", "C_GossipInfo", "C_Timer", "ClearOverrideBindings",
  "CompleteQuest", "CopyTable", "CreateFrame", "GetActiveTitle", "GetAvailableTitle",
  "GetBindingAction", "GetBindingKey", "GetContainerItemInfo", "GetContainerNumSlots",
  "GetCurrentBindingSet", "GetItemInfo", "GetNumActiveQuests", "GetNumAvailableQuests",
  "GetNumQuestChoices", "GetNumQuestItems", "GetQuestItemInfo", "GetQuestReward", "GetTitleText",
  "GossipFrame", "HideUIPanel", "InCombatLockdown", "InterfaceOptionsFrame",
  "InterfaceOptions_AddCategory", "IsQuestCompletable", "IsShiftKeyDown", "QuestFrame",
  "SaveBindings", "SelectActiveQuest", "SelectAvailableQuest", "SetBinding",
  "SetOverrideBinding", "Settings", "SettingsPanel", "UIParent", "UISpecialFrames", "UnitExists",
  "UnitName", "strjoin", "strtrim", "tinsert", "tostringall",
}

-- Turning in quests, the borrowed key and the settings window.
local T = dofile("tests/check.lua")
local U = dofile("tests/uistub.lua")
local check = T.check
local NPC, QUEST = "Witch Doctor Mau'ari", "Winterfall E'ko"

local have, bound, bindings, did = 5, nil, {}, {}
local target, npc, title, completable, choices, offered = nil, NPC, QUEST, true, 1, nil
local function does(what) return function(a) did[#did + 1] = what .. (a and " " .. tostring(a) or "") end end
local function did_(what) for _, d in ipairs(did) do if d == what then return true end end return false end

UnitName = function(u) if u == "target" then return target end return npc end
UnitExists = function(u) return u ~= "target" or target ~= nil end
C_Container = {
  GetContainerNumSlots = function(bag) return bag == 4 and 1 or 0 end,
  GetContainerItemInfo = function()
    if have > 0 then return { hyperlink = "|Hitem:1|h[Winterfall E'ko]|h", stackCount = have } end
  end,
}
GetBindingKey = function(action) return bindings[action] end
GetBindingAction = function(key) for a, k in pairs(bindings) do if k == key then return a end end return "" end
SetBinding = function(key, action)
  for a, k in pairs(bindings) do if k == key then bindings[a] = nil end end
  if action then bindings[action] = key end
end
SaveBindings, GetCurrentBindingSet = function() end, function() return 1 end
SetOverrideBinding = function(_, _, key, action) bound = key .. " " .. action end
ClearOverrideBindings = function() bound = nil end
C_GossipInfo = {
  GetActiveQuests = function() return offered or {} end,
  GetAvailableQuests = function() return {} end,
  SelectActiveQuest = does("active"), SelectAvailableQuest = does("available"),
}
GossipFrame, QuestFrame = CreateFrame("Frame"), CreateFrame("Frame")
GetNumActiveQuests, GetNumAvailableQuests = function() return 0 end, function() return 2 end
GetActiveTitle = function() end
GetAvailableTitle = function(i) return i == 2 and QUEST or "Something else" end
SelectActiveQuest, SelectAvailableQuest = does("active"), does("available")
GetTitleText = function() return title end
IsQuestCompletable = function() return completable end
GetNumQuestChoices = function() return choices end
AcceptQuest, CompleteQuest, GetQuestReward = does("accept"), does("complete"), does("reward")
GetNumQuestItems = function() return 1 end
GetQuestItemInfo = function() return "Winterfall E'ko", 1, 5 end

assert(loadfile("EkoTurnIn.lua"))("EkoTurnIn", {})
U.event("ADDON_LOADED", "EkoTurnIn")
U.event("PLAYER_LOGIN")
local DB = EkoTurnInDB
check(#DB.entries == 7 and not DB.enabled, "starts with the seven E'ko quests, switched off")
check(bindings.EKOTURNIN_INTERACT == ".", "default key set in the Keybindings menu")

local function window(event) did = {} U.event(event) end
offered = { { title = QUEST, questID = 42 } }
window("GOSSIP_SHOW")
check(#did == 0, "does nothing while switched off")
SlashCmdList.EKOTURNIN("on")

-- key
target = NPC
U.event("PLAYER_TARGET_CHANGED")
check(bound == ". INTERACTTARGET", "key becomes Interact while the NPC is targeted")
U.combat = false
U.event("PLAYER_REGEN_DISABLED")
check(bound == nil, "key is given back when combat starts")
U.event("PLAYER_REGEN_ENABLED")
check(bound ~= nil, "and borrowed again after combat")
target = "Some Guard"
U.event("PLAYER_TARGET_CHANGED")
check(bound == nil, "key is left alone with any other target")

-- quest steps
window("GOSSIP_SHOW")
check(did_("active 42"), "picks the quest from the gossip window")
window("QUEST_GREETING")
check(did_("available 2"), "picks the quest from a plain quest list")
window("QUEST_DETAIL")
check(did_("accept"), "accepts it")
window("QUEST_PROGRESS")
check(did_("complete"), "hands the items in")
window("QUEST_COMPLETE")
check(did_("reward 1"), "takes the reward")
choices = 2
window("QUEST_COMPLETE")
check(#did == 0, "leaves a choice of rewards to you")
choices, title = 1, "A quest not in the list"
window("QUEST_DETAIL")
check(#did == 0, "leaves other quests alone")
title = QUEST
U.shift = true
window("QUEST_DETAIL")
check(#did == 0, "Shift skips it")
U.shift = false
have = 2
window("GOSSIP_SHOW")
check(#did == 0, "waits until you carry enough items")
have = 5
U.pump(2)

-- late data
offered = nil
window("GOSSIP_SHOW")
offered = { { title = QUEST, questID = 42 } }
U.pump(0.5)
check(did_("active 42"), "tries again when the quest list arrives late")
offered = nil
window("GOSSIP_SHOW")
GossipFrame:Hide()
offered = { { title = QUEST, questID = 42 } }
U.pump(2)
check(#did == 0, "stops trying once the window is closed")

-- settings window
SlashCmdList.EKOTURNIN("")
local gui = EkoTurnInFrame
check(gui:IsShown(), "/eko opens the window")
check(U.overlaps(gui, "window") == 0, "nothing overlaps")
U.find(gui, "Fill from quest window"):Click()
U.find(gui, "Add turn-in"):Click()
local e = DB.entries[8]
check(e and e.quest == QUEST and e.need == 5 and e.on, "fill from the quest window and add")
check(U.clickAll(gui) > 10, "every control clicks")
T.done()

-- Eko Turn-In: auto turn-in for repeatable "bring me X items" quests.
--
-- WoW does not let addons open an NPC conversation on their own (it needs a
-- real key press). So while a configured NPC is targeted and you carry enough
-- of the item, the addon makes your chosen key (default ".") "Interact with
-- Target". Press it and the addon picks the quest, hands in and takes the reward.
--
-- /eko          open settings
-- /eko on|off   switch automation on/off
-- /eko status   print what the addon sees
-- /eko debug    print each turn-in step (and why one was skipped)
-- Hold Shift while talking to an NPC to skip automation once.

local TAG = "|cff66ccffEko Turn-In:|r "
local MAX_ROWS = 10

-- Default turn-ins: all E'ko quests at Witch Doctor Mau'ari (Everlook),
-- in the order she lists them. Amounts other than Winterfall are assumed 3;
-- if one is wrong, re-add it with "Fill from quest window".
local MAUARI = "Witch Doctor Mau'ari"
local EKO = {
  "Wildkin E'ko", "Frostmaul E'ko", "Ice Thistle E'ko", "Chillwind E'ko",
  "Shardtooth E'ko", "Winterfall E'ko", "Frostsaber E'ko",
}

local function defaultEntries()
  local t = {}
  for _, name in ipairs(EKO) do
    t[#t + 1] = { npc = MAUARI, quest = name, item = name, need = 3, on = true }
  end
  return t
end

local DEFAULTS = {
  enabled = false,
  key = ".",
  entries = defaultEntries(),
}

local DB                      -- saved settings, set on ADDON_LOADED
local boundKey                -- key currently bound to Interact, or nil
local lastKey                 -- last known key from the Keybindings menu
local f = CreateFrame("Frame")

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

-- Lowercase and strip spaces/punctuation (incl. the curly apostrophe), so
-- "Mau'ari", "Mau’ari" and "mauari" all compare equal.
local function norm(s)
  if not s then return "" end
  s = s:gsub("\226\128\153", "")
  s = s:lower():gsub("[%p%s]", "")
  return s
end

local function same(a, b) return a and b and norm(a) == norm(b) end

-- /eko debug: print one line per step, so a failed turn-in says why.
local function dbg(...)
  if DB and DB.debug then print(TAG .. "|cff999999" .. strjoin(" ", tostringall(...)) .. "|r") end
end

local function itemCount(itemName)
  local want, n = norm(itemName), 0
  local C = C_Container
  for bag = 0, 4 do
    local slots = (C and C.GetContainerNumSlots and C.GetContainerNumSlots(bag))
      or (GetContainerNumSlots and GetContainerNumSlots(bag)) or 0
    for slot = 1, slots do
      local link, cnt
      if C and C.GetContainerItemInfo then
        local info = C.GetContainerItemInfo(bag, slot)
        if info then
          link, cnt = info.hyperlink, info.stackCount
          if not link and info.itemID then link = "[" .. (GetItemInfo(info.itemID) or "") .. "]" end
        end
      elseif GetContainerItemInfo then
        local _, c, _, _, _, _, l = GetContainerItemInfo(bag, slot)
        link, cnt = l, c
      end
      local name = link and link:match("%[(.-)%]")
      if name and norm(name) == want then n = n + (cnt or 1) end
    end
  end
  return n
end

-- First enabled entry for this NPC that we have enough items for.
local function readyEntryForNpc(npcName)
  if not npcName then return end
  for _, e in ipairs(DB.entries) do
    if e.on and same(e.npc, npcName) and itemCount(e.item) >= (e.need or 1) then
      return e
    end
  end
end

-- Enabled entry matching the open quest window (by quest title and NPC).
local function entryForQuest(title)
  local npc = UnitName("npc")
  for _, e in ipairs(DB.entries) do
    if e.on and same(e.quest, title) and (not npc or same(e.npc, npc)) then
      return e
    end
  end
end

---------------------------------------------------------------------------
-- Key binding (only while a ready NPC is targeted)
---------------------------------------------------------------------------

local function setBound(key)
  if InCombatLockdown() or key == boundKey then return end
  ClearOverrideBindings(f)
  boundKey = nil
  if key and key ~= "" then
    SetOverrideBinding(f, true, key, "INTERACTTARGET")
    boundKey = key
  end
end

-- The key itself lives in the game's Keybindings menu (Bindings.xml), so it
-- can be set there like any other addon key. The addon only "borrows" that
-- key for Interact with Target while a ready NPC is targeted.
BINDING_HEADER_EKOTURNIN = "Eko Turn-In"
BINDING_NAME_EKOTURNIN_INTERACT = "Turn in (talk to targeted NPC)"
local ACTION = "EKOTURNIN_INTERACT"

local function getKey()
  return (GetBindingKey(ACTION))
end

local function setKey(key)
  if InCombatLockdown() then
    print(TAG .. "can't change key bindings in combat.")
    return false
  end
  for _, k in ipairs({ GetBindingKey(ACTION) }) do SetBinding(k) end
  if key then SetBinding(key, ACTION) end
  SaveBindings(GetCurrentBindingSet())
  return true
end

local function update()
  if not DB then return end
  local e = DB.enabled and UnitExists("target") and readyEntryForNpc(UnitName("target"))
  local before = boundKey
  setBound(e and getKey() or nil)
  if e and boundKey and boundKey ~= before then
    print(TAG .. UnitName("target") .. " targeted - press " .. boundKey
      .. " to turn in " .. e.item .. " (" .. itemCount(e.item) .. " in bags).")
  end
end

-- Runs when the key is pressed but no ready NPC is targeted (otherwise the
-- key is temporarily Interact with Target and this never fires).
function EkoTurnIn_OnBinding()
  if not DB then return end
  if not DB.enabled then
    print(TAG .. "automation is off - turn it on in /eko.")
  else
    print(TAG .. "target a turn-in NPC while carrying enough items first.")
  end
end

---------------------------------------------------------------------------
-- Turn-in automation
---------------------------------------------------------------------------

-- Picks the first ready entry's quest from the NPC's list. Works for both
-- kinds of NPC window: gossip (GOSSIP_SHOW) and the plain quest list some
-- NPCs open instead (QUEST_GREETING). Returns picked, and whether this NPC
-- is in the list at all (only then is it worth retrying).
local function pickQuest(event)
  local npc = UnitName("npc")
  local active, available, selActive, selAvailable = {}, {}, nil, nil
  if event == "GOSSIP_SHOW" then
    local G = C_GossipInfo
    if not G then return end
    for _, q in ipairs(G.GetActiveQuests() or {}) do active[#active + 1] = { q.title, q.questID } end
    for _, q in ipairs(G.GetAvailableQuests() or {}) do available[#available + 1] = { q.title, q.questID } end
    selActive, selAvailable = G.SelectActiveQuest, G.SelectAvailableQuest
  else
    for i = 1, (GetNumActiveQuests() or 0) do active[#active + 1] = { GetActiveTitle(i), i } end
    for i = 1, (GetNumAvailableQuests() or 0) do available[#available + 1] = { GetAvailableTitle(i), i } end
    selActive, selAvailable = SelectActiveQuest, SelectAvailableQuest
  end
  local relevant = false
  for _, e in ipairs(DB.entries) do
    if e.on and same(e.npc, npc) then
      if not relevant then
        relevant = true
        dbg(event, "npc=" .. tostring(npc), "active=" .. #active, "available=" .. #available)
      end
      local have = itemCount(e.item)
      if have >= (e.need or 1) then
        for _, q in ipairs(active) do
          if same(q[1], e.quest) then dbg("picking active", q[1]) selActive(q[2]) return true end
        end
        for _, q in ipairs(available) do
          if same(q[1], e.quest) then dbg("picking available", q[1]) selAvailable(q[2]) return true end
        end
        dbg(e.quest, "not offered by this NPC right now")
      else
        dbg(e.quest, "skipped:", have .. "/" .. (e.need or 1), e.item)
      end
    end
  end
  if relevant then dbg("nothing to pick") end
  return false, relevant
end

-- Quest and bag data can lag a frame behind the window opening, which made
-- a step silently do nothing. So each step is retried a few times while
-- the same window is still open.
local RETRIES, RETRY_DELAY = 5, 0.2
local stepToken = 0

local function windowOpen(event)
  if event == "GOSSIP_SHOW" then return GossipFrame and GossipFrame:IsShown() end
  return QuestFrame and QuestFrame:IsShown()
end

local function runStep(event, try)
  if not DB.enabled then return end
  if IsShiftKeyDown() then dbg(event, "skipped: Shift held") return end
  local done, retry
  if event == "GOSSIP_SHOW" or event == "QUEST_GREETING" then
    local relevant
    done, relevant = pickQuest(event)
    retry = not done and relevant
  else
    local title = GetTitleText()
    local e = entryForQuest(title)
    if not e then dbg(event, "'" .. tostring(title) .. "' is not in your list") return end
    if event == "QUEST_DETAIL" then
      dbg(event, "accepting", title) AcceptQuest() done = true
    elseif event == "QUEST_PROGRESS" then
      if IsQuestCompletable() then
        dbg(event, "handing in", title) CompleteQuest() done = true
      else
        dbg(event, title, "not completable yet (" .. itemCount(e.item) .. "/" .. (e.need or 1) .. ")")
        retry = true
      end
    elseif event == "QUEST_COMPLETE" then
      local n = GetNumQuestChoices() or 0
      if n <= 1 then dbg(event, "taking reward", title) GetQuestReward(1) done = true
      else dbg(event, title, "has " .. n .. " reward choices - pick one yourself") end
    end
  end
  if retry and try < RETRIES then
    local token = stepToken
    C_Timer.After(RETRY_DELAY, function()
      -- Give up if another window opened meanwhile or this one closed.
      if token == stepToken and windowOpen(event) then runStep(event, try + 1) end
    end)
  end
end

---------------------------------------------------------------------------
-- Settings panel (lives in the game's Options -> AddOns list, like
-- Blizzard's own panels; /eko opens it)
---------------------------------------------------------------------------

local gui, category
local PAD, COL2 = 16, 330

local function label(parent, text, template)
  local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlightSmall")
  fs:SetText(text or "")
  fs:SetJustifyH("LEFT")
  return fs
end

local function editBox(parent, width)
  local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
  eb:SetSize(width, 20)
  eb:SetAutoFocus(false)
  eb:SetScript("OnEscapePressed", function(s) s:ClearFocus() end)
  eb:SetScript("OnEnterPressed", function(s) s:ClearFocus() end)
  return eb
end

local function button(parent, text, width)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 22)
  b:SetText(text)
  return b
end

local function divider(parent, anchor, y)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetColorTexture(1, 1, 1, 0.15)
  t:SetHeight(1)
  t:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, y)
  t:SetPoint("RIGHT", parent, "RIGHT", -PAD, 0)
  return t
end

local function refreshGUI()
  if not gui or not DB then return end
  gui.enable:SetChecked(DB.enabled)
  if not gui.capturing then gui.keyBtn:SetText(getKey() or "Not set") end
  for i, row in ipairs(gui.rows) do
    local e = DB.entries[i]
    if e then
      local have, need = itemCount(e.item), e.need or 1
      row.check:SetChecked(e.on)
      row.npc:SetText(e.npc)
      row.quest:SetText(e.quest)
      row.count:SetText(string.format("%d / %d  %s", have, need, e.item))
      if have >= need then row.count:SetTextColor(0.3, 1, 0.3)
      else row.count:SetTextColor(0.6, 0.6, 0.6) end
      row:Show()
    else
      row:Hide()
    end
  end
  gui.empty:SetShown(#DB.entries == 0)
end

local function buildGUI()
  -- A normal movable window (not the Options menu): it opens next to the
  -- quest window without closing it, so "Fill from quest window" works.
  gui = CreateFrame("Frame", "EkoTurnInFrame", UIParent, "BasicFrameTemplateWithInset")
  gui:SetSize(620, 470 + MAX_ROWS * 24)
  gui:SetPoint("LEFT", UIParent, "CENTER", -120, 0)
  gui:SetFrameStrata("DIALOG")
  gui:SetToplevel(true)
  gui:SetClampedToScreen(true)
  gui:EnableMouse(true)
  gui:SetMovable(true)
  gui:RegisterForDrag("LeftButton")
  gui:SetScript("OnDragStart", gui.StartMoving)
  gui:SetScript("OnDragStop", gui.StopMovingOrSizing)
  tinsert(UISpecialFrames, "EkoTurnInFrame") -- Esc closes it
  gui:Hide()
  gui:SetScript("OnShow", refreshGUI)
  gui:SetScript("OnHide", function()
    if gui.capturing and gui.stopCapture then gui.stopCapture() end
    for _, eb in pairs(gui.fields or {}) do eb:ClearFocus() end
  end)

  -- Title in the window's title bar, grey description below
  local title = label(gui, "Eko Turn-In", "GameFontHighlight")
  title:SetPoint("TOP", gui, "TOP", 0, -5)
  local desc = label(gui, "Right-click a listed NPC (or target it and press your interact key) while carrying "
    .. "enough items: the addon picks the quest, hands in and takes the reward. Hold Shift to skip once.")
  desc:SetPoint("TOPLEFT", gui, "TOPLEFT", PAD, -36)
  desc:SetPoint("RIGHT", gui, "RIGHT", -PAD, 0)
  desc:SetTextColor(0.8, 0.8, 0.8)

  -- General
  local enable = CreateFrame("CheckButton", nil, gui, "UICheckButtonTemplate")
  enable:SetPoint("TOPLEFT", desc, "BOTTOMLEFT", -4, -14)
  enable:SetScript("OnClick", function(s)
    DB.enabled = s:GetChecked() and true or false
    print(TAG .. (DB.enabled and "on" or "off"))
    update()
  end)
  label(gui, "Enable automation", "GameFontHighlight"):SetPoint("LEFT", enable, "RIGHT", 2, 1)
  gui.enable = enable

  local keyLabel = label(gui, "Interact key", "GameFontHighlight")
  keyLabel:SetPoint("TOPLEFT", enable, "BOTTOMLEFT", 4, -12)
  local keyBtn = button(gui, "", 110)
  keyBtn:SetPoint("LEFT", keyLabel, "LEFT", 110, 0)
  local keyHint = label(gui, "")
  keyHint:SetPoint("LEFT", keyBtn, "RIGHT", 10, 0)
  gui.keyBtn = keyBtn

  -- Key capture runs on a separate frame that only gets keyboard input while
  -- you are actively picking a key. (A frame with an OnKeyDown script grabs
  -- the keyboard as soon as it is shown, which is why the old picker started
  -- listening the moment the panel opened.)
  local catcher = CreateFrame("Frame", nil, gui)
  catcher:EnableKeyboard(false)

  local function setHint(capturing)
    if capturing then
      keyHint:SetText("Press the new key now. Esc or click again to cancel.")
      keyHint:SetTextColor(1, 0.82, 0)
    else
      keyHint:SetText("Click to change. Also in Options > Keybindings > Eko Turn-In.")
      keyHint:SetTextColor(0.6, 0.6, 0.6)
    end
  end

  local function stopCapture()
    catcher:SetScript("OnKeyDown", nil)
    catcher:EnableKeyboard(false)
    gui.capturing = false
    setHint(false)
    refreshGUI()
  end
  gui.stopCapture = stopCapture

  keyBtn:SetScript("OnClick", function(s)
    if gui.capturing then stopCapture() return end
    for _, eb in pairs(gui.fields or {}) do eb:ClearFocus() end
    gui.capturing = true
    s:SetText("...")
    setHint(true)
    catcher:SetScript("OnKeyDown", function(_, key)
      if key:match("SHIFT") or key:match("CTRL") or key:match("ALT") then return end
      if key ~= "ESCAPE" and setKey(key) then
        setBound(nil) -- rebind with the new key
        update()
        print(TAG .. "interact key set to " .. key)
      end
      stopCapture()
    end)
    catcher:EnableKeyboard(true)
  end)
  setHint(false)

  -- Turn-in list
  local listHead = label(gui, "Turn-ins", "GameFontNormal")
  listHead:SetPoint("TOPLEFT", keyLabel, "BOTTOMLEFT", 0, -22)
  local line1 = divider(gui, listHead, -4)

  local colNpc = label(gui, "NPC", "GameFontNormalSmall")
  colNpc:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 30, -6)
  local colQuest = label(gui, "Quest", "GameFontNormalSmall")
  colQuest:SetPoint("LEFT", colNpc, "LEFT", 170, 0)
  local colItems = label(gui, "Items", "GameFontNormalSmall")
  colItems:SetPoint("LEFT", colQuest, "LEFT", 170, 0)

  gui.rows = {}
  for i = 1, MAX_ROWS do
    local row = CreateFrame("Frame", nil, gui)
    row:SetHeight(24)
    row:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 0, -22 - (i - 1) * 24)
    row:SetPoint("RIGHT", gui, "RIGHT", -PAD, 0)

    local bg = row:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, (i % 2 == 0) and 0.04 or 0)

    row.check = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
    row.check:SetSize(22, 22)
    row.check:SetPoint("LEFT", 2, 0)
    row.check:SetScript("OnClick", function(s)
      DB.entries[i].on = s:GetChecked() and true or false
      update()
    end)

    row.npc = label(row, "", "GameFontHighlightSmall")
    row.npc:SetPoint("LEFT", 30, 0)
    row.npc:SetWidth(162)
    row.quest = label(row, "", "GameFontHighlightSmall")
    row.quest:SetPoint("LEFT", 200, 0)
    row.quest:SetWidth(162)
    row.count = label(row, "", "GameFontHighlightSmall")
    row.count:SetPoint("LEFT", 370, 0)
    row.count:SetPoint("RIGHT", -80, 0)

    row.del = button(row, "Remove", 72)
    row.del:SetHeight(20)
    row.del:SetPoint("RIGHT", -2, 0)
    row.del:SetScript("OnClick", function()
      table.remove(DB.entries, i)
      refreshGUI()
      update()
    end)

    gui.rows[i] = row
  end
  gui.empty = label(gui, "No turn-ins yet - add one below.")
  gui.empty:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 30, -28)
  gui.empty:SetTextColor(0.6, 0.6, 0.6)

  -- Add form
  local formHead = label(gui, "Add a turn-in", "GameFontNormal")
  formHead:SetPoint("TOPLEFT", line1, "BOTTOMLEFT", 0, -30 - MAX_ROWS * 24)
  local line2 = divider(gui, formHead, -4)
  local formHint = label(gui, "Easiest: open the quest's hand-in window (the one with 'Required items'), "
    .. "then click 'Fill from quest window' and 'Add'.")
  formHint:SetPoint("TOPLEFT", line2, "BOTTOMLEFT", 0, -8)
  formHint:SetPoint("RIGHT", gui, "RIGHT", -PAD, 0)
  formHint:SetTextColor(0.8, 0.8, 0.8)

  local fields = {}
  local function field(key, text, width, x, y)
    local l = label(gui, text, "GameFontNormalSmall")
    l:SetPoint("TOPLEFT", formHint, "BOTTOMLEFT", x, y)
    local eb = editBox(gui, width)
    eb:SetPoint("TOPLEFT", l, "BOTTOMLEFT", 6, -4)
    fields[key] = eb
  end
  field("npc",   "NPC name",   200, 0,    -14)
  field("quest", "Quest name", 200, COL2, -14)
  field("item",  "Item name",  200, 0,    -60)
  field("need",  "Amount",     50,  COL2, -60)
  fields.need:SetNumeric(true)
  gui.fields = fields

  local useTarget = button(gui, "Use target", 90)
  useTarget:SetPoint("LEFT", fields.npc, "RIGHT", 10, 0)
  useTarget:SetScript("OnClick", function()
    if UnitExists("target") then fields.npc:SetText(UnitName("target")) end
  end)

  local fromQuest = button(gui, "Fill from quest window", 170)
  fromQuest:SetPoint("TOPLEFT", fields.item, "BOTTOMLEFT", -6, -16)
  fromQuest:SetScript("OnClick", function()
    if not (QuestFrame and QuestFrame:IsShown()) then
      print(TAG .. "Open the quest's hand-in window first (the one with 'Required items').")
      return
    end
    fields.npc:SetText(UnitName("npc") or "")
    fields.quest:SetText(GetTitleText() or "")
    if (GetNumQuestItems() or 0) > 0 then
      local name, _, count = GetQuestItemInfo("required", 1)
      fields.item:SetText(name or "")
      fields.need:SetText(tostring(count or 1))
    end
  end)

  local add = button(gui, "Add turn-in", 110)
  add:SetPoint("LEFT", fromQuest, "RIGHT", 8, 0)
  add:SetScript("OnClick", function()
    local e = {
      npc = strtrim(fields.npc:GetText()),
      quest = strtrim(fields.quest:GetText()),
      item = strtrim(fields.item:GetText()),
      need = tonumber(fields.need:GetText()) or 1,
      on = true,
    }
    if e.npc == "" or e.quest == "" or e.item == "" then
      print(TAG .. "Fill in NPC, quest and item.")
      return
    end
    if #DB.entries >= MAX_ROWS then
      print(TAG .. "List is full (" .. MAX_ROWS .. "). Remove one first.")
      return
    end
    table.insert(DB.entries, e)
    for _, eb in pairs(fields) do eb:SetText(""); eb:ClearFocus() end
    refreshGUI()
    update()
  end)

  local clear = button(gui, "Clear", 70)
  clear:SetPoint("LEFT", add, "RIGHT", 8, 0)
  clear:SetScript("OnClick", function()
    for _, eb in pairs(fields) do eb:SetText(""); eb:ClearFocus() end
  end)

  -- Small entry in Options -> AddOns that just opens this window
  local opt = CreateFrame("Frame")
  opt.name = "Eko Turn-In"
  local ot = label(opt, "Eko Turn-In", "GameFontNormalLarge")
  ot:SetPoint("TOPLEFT", PAD, -PAD)
  local od = label(opt, "Settings open in their own window so they can stay open next to a quest window. "
    .. "You can also type /eko.")
  od:SetPoint("TOPLEFT", ot, "BOTTOMLEFT", 0, -8)
  od:SetPoint("RIGHT", opt, "RIGHT", -PAD, 0)
  local ob = button(opt, "Open Eko Turn-In settings", 200)
  ob:SetPoint("TOPLEFT", od, "BOTTOMLEFT", 0, -14)
  ob:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
    if InterfaceOptionsFrame and InterfaceOptionsFrame:IsShown() then HideUIPanel(InterfaceOptionsFrame) end
    gui:Show()
  end)
  if Settings and Settings.RegisterCanvasLayoutCategory then
    category = Settings.RegisterCanvasLayoutCategory(opt, opt.name)
    Settings.RegisterAddOnCategory(category)
  elseif InterfaceOptions_AddCategory then
    InterfaceOptions_AddCategory(opt)
  end
end

local function toggleGUI()
  if not gui then buildGUI() end
  gui:SetShown(not gui:IsShown())
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function reg(event)
  if not pcall(f.RegisterEvent, f, event) then
    print(TAG .. "event not available on this client: " .. event)
  end
end

reg("ADDON_LOADED")
reg("PLAYER_LOGIN")
reg("UPDATE_BINDINGS")
reg("PLAYER_TARGET_CHANGED")
reg("BAG_UPDATE")
reg("PLAYER_REGEN_DISABLED")
reg("PLAYER_REGEN_ENABLED")
reg("GOSSIP_SHOW")
reg("QUEST_GREETING")
reg("QUEST_DETAIL")
reg("QUEST_PROGRESS")
reg("QUEST_COMPLETE")

f:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= "EkoTurnIn" then return end
    EkoTurnInDB = EkoTurnInDB or CopyTable(DEFAULTS)
    DB = EkoTurnInDB
    if DB.enabled == nil then DB.enabled = DEFAULTS.enabled end
    DB.key = DB.key or DEFAULTS.key
    DB.entries = DB.entries or {}
    -- One-time: add any default E'ko quests missing from older settings,
    -- keeping the user's own entries and order.
    if not DB.ekoDefaultsAdded then
      for _, d in ipairs(defaultEntries()) do
        local found = false
        for _, e in ipairs(DB.entries) do
          if same(e.quest, d.quest) and same(e.npc, d.npc) then found = true break end
        end
        if not found and #DB.entries < MAX_ROWS then table.insert(DB.entries, d) end
      end
      DB.ekoDefaultsAdded = true
    end
    if not gui then buildGUI() end -- so it shows up in Options -> AddOns
    print(TAG .. "loaded (" .. (DB.enabled and "on" or "off") .. "). Type /eko for settings.")
    return
  end
  if not DB then return end

  if event == "PLAYER_LOGIN" then
    -- One-time move of the old addon-only key into the game's Keybindings.
    if not DB.bindMigrated and not getKey() then
      local k = DB.key or DEFAULTS.key
      local current = GetBindingAction(k)
      if current == nil or current == "" then
        setKey(k)
      else
        print(TAG .. "'" .. k .. "' is already used by another binding. Set a key in "
          .. "Options > Keybindings > Eko Turn-In or in /eko.")
      end
    end
    DB.bindMigrated = true
    lastKey = getKey()
    update()
    return
  elseif event == "UPDATE_BINDINGS" then
    -- Key changed in the Keybindings menu: move the temporary override too.
    local k = getKey()
    if k ~= lastKey then
      lastKey = k
      setBound(nil)
      update()
      if gui and gui:IsShown() then refreshGUI() end
    end
    return
  elseif event == "PLAYER_REGEN_DISABLED" then
    setBound(nil)
    return
  elseif event == "PLAYER_TARGET_CHANGED" or event == "BAG_UPDATE"
      or event == "PLAYER_REGEN_ENABLED" then
    update()
    if event == "BAG_UPDATE" and gui and gui:IsShown() then refreshGUI() end
    return
  end

  stepToken = stepToken + 1 -- a new window cancels pending retries
  runStep(event, 0)
end)

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

SLASH_EKOTURNIN1 = "/eko"
SlashCmdList.EKOTURNIN = function(msg)
  msg = strtrim(msg or ""):lower()
  if not DB then return end
  if msg == "on" or msg == "off" then
    DB.enabled = (msg == "on")
    update()
    if gui and gui:IsShown() then refreshGUI() end
    print(TAG .. msg)
  elseif msg == "debug" then
    DB.debug = not DB.debug
    print(TAG .. "debug " .. (DB.debug and "on - each turn-in step is printed in chat" or "off"))
  elseif msg == "status" then
    local t = UnitExists("target") and UnitName("target") or "none"
    local k = getKey()
    print(TAG .. "enabled=" .. tostring(DB.enabled) .. ", key=" .. tostring(k)
      .. ", target=" .. t .. ", key bound=" .. tostring(boundKey ~= nil)
      .. ", key does=" .. tostring(k and GetBindingAction(k, true)))
    for i, e in ipairs(DB.entries) do
      print(TAG .. i .. ". " .. e.npc .. " / " .. e.quest .. " / " .. e.item
        .. " " .. itemCount(e.item) .. "/" .. (e.need or 1) .. (e.on and "" or " (off)"))
    end
  else
    toggleGUI()
  end
end

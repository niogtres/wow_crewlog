-- Safer loot rolls (big Greed/Pass, Need only with Shift), quest zone focus (the tracker shows this zone's quests) and
-- bag pins (pinned items go back to their slots after Clean Up Bags).
-- Run: lua5.1 addon/tests/comfort_test.lua
local H = dofile("addon/tests/harness.lua")
local st = H.state

local passed, failed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end

-- The game's roll window: three buttons with real OnClick scripts that record the roll.
local rolled = {}
local function gameButton(kind, enabled)
  local b = { scripts = {}, enabled = enabled ~= false, alpha = 1 }
  function b:GetScript(n) return self.scripts[n] end
  function b:SetScript(n, fn) self.scripts[n] = fn end
  function b:HookScript(n, fn) local o = self.scripts[n]; self.scripts[n] = function(...) if o then o(...) end fn(...) end end
  function b:IsEnabled() return self.enabled end
  function b:SetAlpha(a) self.alpha = a end
  function b:Click() self.scripts.OnClick(self) end
  b.scripts.OnClick = function() rolled[#rolled + 1] = kind end
  return b
end
local win = CreateFrame("Frame", "GroupLootFrame1")
win.NeedButton, win.GreedButton, win.PassButton = gameButton("need"), gameButton("greed"), gameButton("pass")
win.HookScript = function(self, n, fn) self.onShow = fn end

-- The quest tracker.
local watches = {}
C_QuestLog.GetNumQuestWatches = function() return #watches end
C_QuestLog.GetQuestIDForQuestWatchIndex = function(i) return watches[i] end
C_QuestLog.AddQuestWatch = function(id) table.insert(watches, 1, id) end
C_QuestLog.RemoveQuestWatch = function(id) for i, w in ipairs(watches) do if w == id then table.remove(watches, i) return end end end
local onMap = {}
local getInfo = C_QuestLog.GetInfo
C_QuestLog.GetQuestsOnMap = function(m)
  local out = {}
  for id, map in pairs(onMap) do if map == m then out[#out + 1] = { questID = id, x = 0.5, y = 0.5 } end end
  return out
end
-- isOnMap follows the world map's last map (here the Barrens), not where you are: focus mustn't go by it.
C_QuestLog.GetInfo = function(i) local info = getInfo(i); if info and onMap[info.questID] == 1413 then info.isOnMap = true end return info end

-- Bags: two bags of 4 slots holding item ids, a cursor (pick up, then put down swaps), and a sort that packs by id.
local bags = { [0] = {}, [1] = {} }
local function fill(b0, b1) for s = 1, 4 do bags[0][s] = b0[s] or nil; bags[1][s] = b1[s] or nil end end
local cursor
C_Container = {
  GetContainerNumSlots = function(b) return bags[b] and 4 or 0 end,
  GetContainerItemID = function(b, s) return bags[b] and bags[b][s] end,
  GetContainerItemInfo = function(b, s) local id = bags[b] and bags[b][s]; return id and { itemID = id, isLocked = false } end,
  PickupContainerItem = function(b, s)
    if cursor then
      local here = bags[b][s]
      bags[b][s] = cursor.id
      if here then bags[cursor.b][cursor.s] = here end
      cursor = nil
    elseif bags[b][s] then
      cursor = { id = bags[b][s], b = b, s = s }
      bags[b][s] = nil
    end
  end,
  SortBags = function()
    local all = {}
    for b = 0, 1 do for s = 1, 4 do if bags[b][s] then all[#all + 1] = bags[b][s] end; bags[b][s] = nil end end
    table.sort(all)
    local i = 1
    for b = 0, 1 do for s = 1, 4 do bags[b][s] = all[i]; i = i + 1 end end
  end,
}
CursorHasItem = function() return cursor ~= nil end
ClearCursor = function() if cursor then bags[cursor.b][cursor.s] = cursor.id; cursor = nil end end
C_Item = { GetItemNameByID = function(id) return "Item " .. id end }
NUM_BAG_SLOTS = 1
local alt = false
IsAltKeyDown = function() return alt end
IsControlKeyDown = function() return false end
-- The combined bag: one button per slot, with the game's click handler and a texture for our mark.
local buttons = {}
for b = 0, 1 do
  for s = 1, 4 do
    local btn = { bag = b, slot = s, scripts = {} }
    function btn:GetBagID() return self.bag end
    function btn:GetID() return self.slot end
    function btn:HookScript(n, fn) local o = self.scripts[n]; self.scripts[n] = function(...) if o then o(...) end fn(...) end end
    function btn:CreateTexture()
      local t = setmetatable({ shown = false }, { __index = function() return function(self) return self end end })
      function t:SetShown(v) self.shown = v and true or false end
      function t:Hide() self.shown = false end
      btn.mark = t
      return t
    end
    function btn:Click(mouse) if self.scripts.OnClick then self.scripts.OnClick(self, mouse or "LeftButton") end end
    buttons[b * 4 + s] = btn
  end
end
local bagFrame = CreateFrame("Frame", "ContainerFrameCombinedBags")
-- As the game's combined bag does: its button pool enumerates (button, true), not (index, button).
function bagFrame:EnumerateValidItems() local i = 0 return function() i = i + 1; if buttons[i] then return buttons[i], true end end end
local function btnAt(b, s) return buttons[b * 4 + s] end

local ns = H.load("Crewlog", { "Util.lua", "Sign.lua", "Store.lua", "Harvest.lua", "Collector.lua", "Live.lua", "Crew.lua", "Next.lua", "Tooltips.lua", "Way.lua", "Vendor.lua", "Givers.lua", "Loot.lua", "Focus.lua", "Pins.lua", "Invites.lua", "Route.lua", "Arrow.lua", "UI.lua", "Bar.lua", "Core.lua" })
H.fire("ADDON_LOADED", "Crewlog")
H.fire("PLAYER_LOGIN")
local L, F, P = ns.Loot, ns.Focus, ns.Pins
local function last() return H.chat[#H.chat] or "" end

-- Loot ------------------------------------------------------------------------------------------
check(not L.on(), "safer loot rolls are off to start")
H.fire("START_LOOT_ROLL", 1, 60)
win.NeedButton:Click()
check(rolled[1] == "need" and win.NeedButton.alpha == 1, "off: Need rolls Need as the game has it")

SlashCmdList.CREWLOG("loot")
check(L.on() and last():find("Shift", 1, true), "/cl loot turns it on and says how Need works now")
check(win.NeedButton.alpha < 1, "Need is dimmed")
rolled = {}
H.shift = false
win.NeedButton:Click()
check(#rolled == 0 and last():find("hold Shift", 1, true), "Need without Shift: no roll, a hint instead")
H.shift = true
win.NeedButton:Click()
check(rolled[1] == "need", "Need with Shift rolls Need")
H.shift = false

-- Our big buttons press the game's own.
rolled = {}
check(L.frames()[1] == win, "the game's roll window is found")
local strip = L.strip(win)
local sb = strip and { Greed = strip.buttons.GreedButton, Pass = strip.buttons.PassButton } or {}
check(sb.Greed and sb.Pass, "big Greed and Pass buttons under the roll")
if sb.Greed then sb.Greed.scripts.OnClick(); sb.Pass.scripts.OnClick() end
check(rolled[1] == "greed" and rolled[2] == "pass", "they press the game's Greed and Pass")
rolled = {}
win.GreedButton.enabled = false
if sb.Greed then sb.Greed.scripts.OnClick() end
check(#rolled == 0, "no Greed when the game's Greed can't be pressed")
win.GreedButton.enabled = true

local item
for _, it in ipairs(ns.UI.MenuItems()) do if it.text == "Safer loot rolls" then item = it end end
check(item and item.isOn(), "the compass menu has Safer loot rolls, ticked")
item.run()
check(not L.on() and win.NeedButton.alpha == 1, "off again from the menu: Need as the game has it")
win.NeedButton:Click()
check(rolled[1] == "need", "off: Need rolls without Shift")

-- Focus -----------------------------------------------------------------------------------------
st.map = 1411   -- Durotar
st.log = {
  { header = "Durotar" }, { id = 1, title = "Sarkoth", objs = {} }, { id = 2, title = "Vile Familiars", objs = {} },
  { header = "Mulgore" }, { id = 3, title = "Rite of Strength", objs = {} },
  { header = "Class" }, { id = 4, title = "Call of Fire", objs = {} }, { id = 5, title = "Elsewhere", objs = {} },
}
onMap[4] = 1411   -- a class quest whose goal is in Durotar
onMap[5] = 1413   -- a Barrens quest, on the world map last opened
watches = { 3, 5, 1 }
SlashCmdList.CREWLOG("focus")
local set = {}
for _, w in ipairs(watches) do set[w] = true end
check(set[1] and set[2] and set[4] and not set[3] and not set[5] and #watches == 3, "focus: this zone's quests tracked, the rest not")
check(last():find("tracking 3 quests in Durotar", 1, true) and last():find("2 elsewhere", 1, true), "focus says what it did")
F.run(false)
check(last():find("already", 1, true), "again: nothing to change")
st.map = 1456   -- Thunder Bluff: none of these quests
F.run(false)
check(#watches == 3 and last():find("none of your quests", 1, true), "no quests here: the tracker stays as it was")

check(not F.autoOn(), "following the zone is off to start")
SlashCmdList.CREWLOG("autofocus")
check(F.autoOn(), "/cl autofocus turns it on")
st.map = 1412   -- Mulgore
H.fire("ZONE_CHANGED_NEW_AREA")
check(#watches == 3 and watches[1] ~= 3, "a moment after the zone changes, not yet")
H.advance(3)
check(#watches == 1 and watches[1] == 3, "in Mulgore the tracker shows Mulgore's quest")
H.inCombat = true
st.map = 1411
H.fire("ZONE_CHANGED_NEW_AREA")
H.advance(3)
check(#watches == 1, "not in combat")
H.inCombat = false
H.fire("PLAYER_REGEN_ENABLED")
H.advance(3)
check(#watches == 3, "after the fight it catches up")

-- Bag pins -------------------------------------------------------------------------------------
fill({ 303, nil, 101, 202 }, {})
check(not P.on(), "bag pins are off to start")
alt = true
btnAt(0, 1):Click()
check(next(P.list()) == nil, "off: Alt-click pins nothing")
C_Container.SortBags()
H.advance(2)
check(bags[0][1] == 101, "off: Clean Up Bags sorts everything")

fill({ 303, nil, 101, 202 }, {})
SlashCmdList.CREWLOG("pins")
check(P.on() and last():find("Alt-click", 1, true), "/cl pins turns it on and says how")
btnAt(0, 1):Click("RightButton")
check(next(P.list()) == nil, "Alt with the right button: the game's (use the item), not a pin")
btnAt(0, 1):Click()
check(P.list()["0:1"] == 303 and last():find("Item 303 is pinned", 1, true), "Alt-click pins the item to its slot")
check(btnAt(0, 1).mark.shown and not btnAt(0, 3).mark.shown, "the pinned slot shows the mark")
alt = false
btnAt(0, 4):Click()
check(P.list()["0:4"] == nil, "a plain click pins nothing")
GameTooltip.lines = {}
GameTooltip:SetBagItem(0, 1)
check((GameTooltip.lines[1] or ""):find("pinned", 1, true), "the tooltip says it's pinned")

C_Container.SortBags()
check(bags[0][1] == 101 and bags[0][3] == 303, "the game sorts as usual")
H.advance(0.3)
check(bags[0][1] == 101, "not while the bags are still settling")
H.fire("BAG_UPDATE_DELAYED")
H.advance(2)
check(bags[0][1] == 303 and bags[0][2] == 202 and bags[0][3] == 101, "then the pinned item goes back to its slot")
check(last():find("put 1 pinned item back", 1, true), "and it says so")

-- Two pins, one where the other's item lands.
alt = true
btnAt(0, 2):Click()                 -- 202 pinned to 0:2 (already there)
fill({ 202, 303, nil, 101 }, {})    -- moved around by hand
btnAt(0, 2):Click()                 -- unpin 0:2 ...
btnAt(0, 2):Click()                 -- ... and pin 303 there
alt = false
check(P.list()["0:1"] == 303 and P.list()["0:2"] == 303, "the same item can be pinned to two slots (two stacks)")
fill({ 303, 303, 101, 202 }, {})
C_Container.SortBags()             -- 101, 202, 303, 303
H.advance(2)
check(bags[0][1] == 303 and bags[0][2] == 303, "both stacks back in their slots")

H.inCombat = true
C_Container.SortBags()
H.advance(2)
check(bags[0][1] == 101, "in combat: left for later")
H.inCombat = false
H.fire("PLAYER_REGEN_ENABLED")
H.advance(2)
check(bags[0][1] == 303 and bags[0][2] == 303, "after the fight they go back")

SlashCmdList.CREWLOG("pins")
check(not P.on() and not btnAt(0, 1).mark.shown and P.list()["0:1"] == 303, "off again: marks gone, pins kept for next time")

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

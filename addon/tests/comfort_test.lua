-- Safer loot rolls (our own roll window: big Greed/Pass, Need only with Shift), quest zone focus (the tracker shows this zone's quests) and
-- bag pins (pinned items go back to their slots after Clean Up Bags).
-- Run: lua5.1 addon/tests/comfort_test.lua
local H = dofile("addon/tests/harness.lua")
local st = H.state

local passed, failed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end

-- The game's roll window (hidden while ours is on) and its loot-roll API.
local win = CreateFrame("Frame", "GroupLootFrame1")
win.shown = false
function win:Hide() self.shown = false end
function win:Show() self.shown = true end
function win:IsShown() return self.shown end
local rolled = {}
local items = { [7] = { "icon7", "Sword", 1, 3, false, true, true }, [8] = { "icon8", "Helm", 1, 4, true, false, true } }
GetLootRollItemInfo = function(id) return unpack(items[id]) end
GetLootRollTimeLeft = function() return 30000 end
RollOnLoot = function(id, kind) rolled[#rolled + 1] = { id, kind } end
local function gameOpens(id) win.rollID = id; win:Show() end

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
  for id, map in pairs(onMap) do if map == m then out[#out + 1] = { questID = id, mapID = m, x = 0.5, y = 0.5 } end end
  -- As Forever does: a quest pinned on another map comes along too, with that map's id.
  if m == 1411 then out[#out + 1] = { questID = 3, mapID = 1412, x = 0.5, y = 0.5 } end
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

local ns = H.load("Crewlog", { "Util.lua", "Sign.lua", "Store.lua", "Harvest.lua", "Collector.lua", "Runs.lua", "GuideData.lua", "Guides.lua", "Live.lua", "Crew.lua", "Next.lua", "Tooltips.lua", "Way.lua", "Vendor.lua", "Givers.lua", "Loot.lua", "Focus.lua", "Pins.lua", "Invites.lua", "Route.lua", "Arrow.lua", "UI.lua", "Bar.lua", "Core.lua" })
H.fire("ADDON_LOADED", "Crewlog")
H.fire("PLAYER_LOGIN")
local L, F, P = ns.Loot, ns.Focus, ns.Pins
local function last() return H.chat[#H.chat] or "" end

-- Loot ------------------------------------------------------------------------------------------
check(not L.on(), "safer loot rolls are off to start")
gameOpens(7); H.fire("START_LOOT_ROLL", 7, 60000)
check(win.shown and not L.row(7), "off: the game's own roll window, none of ours")

SlashCmdList.CREWLOG("loot")
check(L.on() and last():find("Shift", 1, true), "/cl loot turns it on and says how Need works now")
gameOpens(8); H.fire("START_LOOT_ROLL", 8, 60000)
local r = L.row(8)
check(r and r.rollID == 8, "on: a row in our own roll window")
check(not win.shown, "and the game's window for that roll is hidden")
check(r and not r.canNeed and r.canGreed, "what the game allows comes along (no Need on this one)")
r.need.scripts.OnClick()
check(#rolled == 0, "no Need when the game allows none")
r.greed.scripts.OnClick()
check(rolled[1] and rolled[1][1] == 8 and rolled[1][2] == 2 and not L.row(8), "Greed rolls Greed and the row goes")

rolled = {}
H.fire("START_LOOT_ROLL", 7, 60000)
r = L.row(7)
H.shift = false
r.need.scripts.OnClick()
check(#rolled == 0 and last():find("hold Shift", 1, true), "Need without Shift: no roll, a hint instead")
H.shift = true
r.need.scripts.OnClick()
check(rolled[1] and rolled[1][2] == 1, "Need with Shift rolls Need")
H.shift = false

rolled = {}
H.fire("START_LOOT_ROLL", 7, 60000)
L.row(7).pass.scripts.OnClick()
check(rolled[1] and rolled[1][2] == 0 and not L.row(7), "Pass passes")
H.fire("START_LOOT_ROLL", 8, 60000)
H.fire("CANCEL_LOOT_ROLL", 8)
check(not L.row(8), "a roll that ends goes from the window")

local item
for _, it in ipairs(ns.UI.MenuItems()) do if it.text == "Safer loot rolls" then item = it end end
check(item and item.isOn(), "the compass menu has Safer loot rolls, ticked")
gameOpens(7); H.fire("START_LOOT_ROLL", 7, 60000)
item.run()
check(not L.on() and not L.row(7) and win.shown, "off again from the menu: an open roll goes back to the game's window")

-- Focus -----------------------------------------------------------------------------------------
st.map = 1411   -- Durotar
st.log = {
  { header = "Durotar" }, { id = 1, title = "Sarkoth", objs = {} }, { id = 2, title = "Vile Familiars", objs = {} },
  -- Filed under Durotar (its quest giver's zone), but its eggs are elsewhere: not pinned on Durotar's map.
  { id = 6, title = "Spider Eggs", objs = { { 0, 15, false } } },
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
local n0 = #H.chat
SlashCmdList.CREWLOG("focus why")
local said = table.concat(H.chat, " | ", n0 + 1)
check(said:find("Call of Fire: on map 1411", 1, true) and said:find("Sarkoth: under Durotar", 1, true)
  and not said:find("Rite of Strength", 1, true), "/cl focus why says which quests count and why")
check(said:find("not Spider Eggs: under Durotar in the log, but its work isn't on this map", 1, true),
  "a quest filed under the zone with its work elsewhere doesn't count, and why says so")
st.map = 1456   -- Thunder Bluff: none of these quests
F.run(false)
check(#watches == 3 and last():find("none of your quests", 1, true), "no quests here: the tracker stays as it was")

-- Crewlog's quest data (the Inbox's questZones): a quest the game doesn't pin but whose objectives are here counts,
-- and one filed under this zone whose objectives the data puts elsewhere doesn't; chat says which and why.
st.map = 1411
Crewlog_Inbox = { questZones = {
  [3] = { work = { 1411 }, turnIn = 1412 },   -- Rite of Strength, filed under Mulgore: its objectives are in Durotar
  [6] = { work = { 1412 } },                  -- Spider Eggs, filed under Durotar: its eggs are in Mulgore
  [2] = { work = {}, turnIn = 1411 },         -- no objective positions known: the log's heading decides
} }
local riteObjs = st.log[6].objs
st.log[6].objs = { { 0, 1, false } }   -- Rite of Strength with its objective still to do
watches = {}
F.run(false)
set = {}
for _, w in ipairs(watches) do set[w] = true end
check(set[1] and set[2] and set[3] and set[4] and not set[6] and not set[5], "the data adds a quest the game doesn't pin here")
check(last():find("tracking 4 quests in Durotar: added", 1, true) and last():find("Rite of Strength", 1, true), "says which quests it added: " .. last())
check(H.chat[#H.chat - 1]:find("not tracked: Spider Eggs (listed under Durotar, but its objectives are in Mulgore)", 1, true),
  "says why a quest filed here isn't tracked: " .. H.chat[#H.chat - 1])
n0 = #H.chat
SlashCmdList.CREWLOG("focus why")
said = table.concat(H.chat, " | ", n0 + 1)
check(said:find("Rite of Strength: its objectives are here", 1, true), "/cl focus why names the data as the reason")
Crewlog_Inbox = nil
st.log[6].objs = riteObjs
st.map = 1456
watches = { 4, 2, 1 }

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

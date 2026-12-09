-- Safer loot rolls (big Greed/Pass, Need only with Shift) and quest zone focus (the tracker shows this zone's quests).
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
C_QuestLog.GetInfo = function(i) local info = getInfo(i); if info and onMap[info.questID] == st.map then info.isOnMap = true end return info end

local ns = H.load("Crewlog", { "Util.lua", "Sign.lua", "Store.lua", "Harvest.lua", "Collector.lua", "Live.lua", "Crew.lua", "Next.lua", "Tooltips.lua", "Way.lua", "Vendor.lua", "Givers.lua", "Loot.lua", "Focus.lua", "Invites.lua", "Route.lua", "Arrow.lua", "UI.lua", "Bar.lua", "Core.lua" })
H.fire("ADDON_LOADED", "Crewlog")
H.fire("PLAYER_LOGIN")
local L, F = ns.Loot, ns.Focus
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

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

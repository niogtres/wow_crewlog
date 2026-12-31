-- At quest givers: accept offered quests and turn in finished ones, each opt-in; a turn-in waits for crewmates on the
-- same quest; Shift leaves the conversation to you. Run: lua5.1 addon/tests/givers_test.lua
local H = dofile("addon/tests/harness.lua")
local st = H.state

local passed, failed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end

-- The quest window: what the open page shows.
local page = {}
local clicks = {}
local function reset(p) page = p or {}; clicks = {} end
local function click(what, arg) clicks[#clicks + 1] = what .. (arg ~= nil and ("(" .. tostring(arg) .. ")") or "") end
AcceptQuest = function() click("accept") end
CompleteQuest = function() click("continue") end
GetQuestReward = function(i) click("reward", i) end
SelectActiveQuest = function(i) click("active", i) end
SelectAvailableQuest = function(i) click("available", i) end
GetQuestID = function() return page.id or 0 end
GetTitleText = function() return page.title or "" end
GetObjectiveText = function() return page.objective or "" end
GetQuestText = function() return "" end
QuestFlagsPVP = function() return page.pvp end
QuestGetAutoAccept = function() return false end
GetSuggestedGroupSize = function() return page.group or 0 end
IsQuestCompletable = function() return page.completable ~= false end
GetQuestMoneyToGet = function() return page.money or 0 end
GetNumQuestCurrencies = function() return 0 end
GetNumQuestItems = function() return page.items and #page.items or 0 end
GetQuestItemInfo = function(_, i) local it = page.items[i]; return "Item", nil, 1, 1, true, it end
GetNumQuestChoices = function() return page.choices or 0 end
GetNumQuestRewards = function() return page.rewards or 0 end
GetNumActiveQuests = function() return page.active and #page.active or 0 end
GetActiveTitle = function(i) return page.active[i].title, page.active[i].done end
GetActiveQuestID = function(i) return page.active[i].id end
GetNumAvailableQuests = function() return page.available or 0 end
UnitIsAFK = function() return false end
local quests, bagsFree = {}, 10
C_Item = { GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, id == 5000 and 12 or 7 end }
C_Container = { GetContainerNumFreeSlots = function(bag) return bag == 0 and bagsFree or 0, 0 end }
-- Added to the harness's quest log; the log count only while a quest page is open (page.logCount).
C_QuestLog.GetQuestTagInfo = function() return page.tag and { tagID = page.tag } end
C_QuestLog.IsQuestTrivial = function() return page.trivial end
C_QuestLog.IsOnQuest = function(id) return quests[id] end
C_QuestLog.GetMaxNumQuestsCanAccept = function() return 20 end
local logEntries = C_QuestLog.GetNumQuestLogEntries
C_QuestLog.GetNumQuestLogEntries = function()
  if page.logCount then return 5, page.logCount end
  return logEntries()
end
C_GossipInfo = {
  GetOptions = function() return page.options or {} end,
  GetActiveQuests = function() return page.gActive or {} end,
  GetAvailableQuests = function() return page.gAvailable or {} end,
  SelectActiveQuest = function(id) click("active", id) end,
  SelectAvailableQuest = function(id) click("available", id) end,
}

local ns = H.load("Crewlog", { "Util.lua", "Sign.lua", "Store.lua", "Harvest.lua", "Collector.lua", "Runs.lua", "GuideData.lua", "Guides.lua", "Live.lua", "Crew.lua", "Next.lua", "Tooltips.lua", "Way.lua", "Vendor.lua", "Givers.lua", "Loot.lua", "Focus.lua", "Pins.lua", "Invites.lua", "Route.lua", "Arrow.lua", "UI.lua", "Bar.lua", "Core.lua" })
H.fire("ADDON_LOADED", "Crewlog")
H.fire("PLAYER_LOGIN")
local G = ns.Givers
local me = st.guid
local function last() return H.chat[#H.chat] or "" end
local function talkTo(event, p, ...) reset(p); H.fire(event, ...) end
local function done() H.fire("QUEST_FINISHED") end

-- 1. Off to start.
talkTo("QUEST_DETAIL", { id = 100, title = "Sting" })
check(#clicks == 0, "accept off to start: nothing clicked")
done()
talkTo("QUEST_COMPLETE", { id = 100, title = "Sting" })
check(#clicks == 0, "turn in off to start: nothing clicked")
done()

-- 2. Turned on from the menu and /cl.
local item
for _, it in ipairs(ns.UI.MenuItems()) do if it.text == "At quest givers" then item = it end end
check(item and item.children[2].text == "Accept quests" and item.children[3].text == "Turn in quests", "the menu has At quest givers")
item.children[2].run()
check(G.acceptOn() and item.children[2].isOn() and last():find("Shift", 1, true), "accept on, says how to skip it")
SlashCmdList.CREWLOG("turnin")
check(G.turnInOn(), "/cl turnin turns turn-ins on")

-- 3. Accepting.
talkTo("QUEST_DETAIL", { id = 100, title = "Sting" })
check(clicks[1] == "accept", "an offered quest is accepted")
H.fire("QUEST_ACCEPTED", 100)
check(last():find("accepted", 1, true) and last():find("Sting", 1, true), "says so once the game confirms")
done()
local function leftBecause(p, words, msg)
  talkTo("QUEST_DETAIL", p)
  check(#clicks == 0 and last():find(words, 1, true), msg .. " (" .. last() .. ")")
  done()
end
leftBecause({ id = 101, title = "Arena", pvp = true }, "PvP", "a PvP quest is yours")
leftBecause({ id = 102, title = "Ogres", tag = 1 }, "group quest", "a group quest is yours")
leftBecause({ id = 103, title = "Walk", objective = "Escort Kinelory to safety." }, "escort", "an escort quest is yours")
leftBecause({ id = 104, title = "Old", trivial = true }, "low-level", "a low-level quest nobody has is yours")
leftBecause({ id = 105, title = "Full", logCount = 20 }, "log is full", "a full log: yours")
st.npcGuid = "Player-6949-0BOB"
leftBecause({ id = 106, title = "Shared" }, "shared", "a quest another player shares is yours")
st.npcGuid = nil
H.shift = true
talkTo("QUEST_DETAIL", { id = 107, title = "Shifty" })
check(#clicks == 0, "Shift: yours")
H.shift = false
talkTo("QUEST_DETAIL", { id = 107, title = "Shifty" })
check(#clicks == 0, "Shift holds for the rest of that conversation")
done()

-- A low-level quest your crew has is taken.
ns.Live.peers["Player-1-CARL"] = { name = "Carl", at = st.time, quests = { [104] = { title = "Old", o = { { h = 1, n = 5 } } } } }
talkTo("QUEST_DETAIL", { id = 104, title = "Old", trivial = true })
check(clicks[1] == "accept", "a low-level quest the crew has is accepted")
done()
ns.Live.peers["Player-1-CARL"] = nil

-- 4. Turning in.
talkTo("QUEST_PROGRESS", { id = 200, title = "Rats", items = { 5000 } })
check(clicks[1] == "continue", "done and takes only quest items: Continue")
talkTo("QUEST_COMPLETE", { id = 200, title = "Rats", choices = 1 })
check(clicks[1] == "reward(1)", "a single reward is taken")
H.fire("QUEST_TURNED_IN", 200)
check(last():find("turned in", 1, true), "says so once the game confirms")
done()
talkTo("QUEST_PROGRESS", { id = 201, title = "Cloth", items = { 7000 } })
check(#clicks == 0 and last():find("quest items", 1, true), "takes other items: yours")
done()
talkTo("QUEST_PROGRESS", { id = 202, title = "Toll", money = 100 })
check(#clicks == 0 and last():find("gold", 1, true), "costs gold: yours")
done()
talkTo("QUEST_COMPLETE", { id = 203, title = "Choice", choices = 3 })
check(#clicks == 0 and last():find("pick your reward", 1, true), "a choice of rewards: yours")
done()
bagsFree = 0
talkTo("QUEST_COMPLETE", { id = 204, title = "Loot", rewards = 1 })
check(#clicks == 0 and last():find("room in your bags", 1, true), "no room for the reward: waits")
bagsFree = 10
done()

-- 5. The crew hold: a crewmate on the same quest who isn't done.
ns.Live.peers["Player-1-CARL"] = { name = "Carl", at = st.time, quests = { [300] = { title = "Boars", o = { { h = 3, n = 8 } } } } }
talkTo("QUEST_PROGRESS", { id = 300, title = "Boars" })
check(#clicks == 0 and last():find("waits for your crew", 1, true) and last():find("Carl 3/8", 1, true), "live crewmate not done: waits and says who")
done()
ns.Live.peers["Player-1-CARL"].at = st.time - 600
talkTo("QUEST_PROGRESS", { id = 300, title = "Boars" })
check(#clicks == 0 and last():find("Carl 3/8 (as of 10 min ago)", 1, true), "a party member gone quiet: says how old the news is: " .. last())
done()
ns.Live.peers["Player-1-CARL"].at = st.time
ns.Live.peers["Player-1-CARL"].quests[300].ready = true
talkTo("QUEST_PROGRESS", { id = 300, title = "Boars" })
check(clicks[1] == "continue", "once they're done it goes through")
done()
ns.Live.peers["Player-1-CARL"] = nil
_G.Crewlog_Inbox = { journals = {
  { title = "Tuesday", toons = { { guid = me, name = "Me" }, { guid = "Player-1-BOB", name = "Brogg", updated = st.time - 7200, quests = { { id = 301, done = 1, total = 3 } } } } },
  { title = "Other", toons = { { guid = "Player-1-ZED", name = "Zed", quests = { { id = 302, done = 0, total = 3 } } } } },
} }
talkTo("QUEST_COMPLETE", { id = 301, title = "Scorpids" })
check(#clicks == 0 and last():find("Brogg 1/3 objectives (as of their last sync, 2 h ago). Click Complete yourself", 1, true),
  "journal mate not done: waits, says how old their progress is: " .. last())
done()
talkTo("QUEST_COMPLETE", { id = 302, title = "Elsewhere" })
check(clicks[1] == "reward(0)", "someone in a journal this toon isn't in doesn't hold it")
done()
_G.Crewlog_Inbox = nil

-- 6. Greetings that offer only quests: straight to your finished one, or the only new one.
talkTo("GOSSIP_SHOW", { gActive = { { questID = 400, isComplete = true } }, gAvailable = { { questID = 401 }, { questID = 402 } } })
check(clicks[1] == "active(400)", "gossip: the finished quest opens")
talkTo("GOSSIP_SHOW", { gAvailable = { { questID = 401 } } })
check(clicks[1] == "available(401)", "gossip: the only new quest opens")
talkTo("GOSSIP_SHOW", { options = { { name = "Let me browse your goods." } }, gAvailable = { { questID = 401 } } })
check(#clicks == 0, "a greeting with other options is yours")
talkTo("QUEST_GREETING", { active = { { title = "Done", done = true, id = 410 } }, available = 2 })
check(clicks[1] == "active(1)", "quest greeting: the finished quest opens")

-- 6b. Quiet: no word for what went through, still one for what waits.
ns.UI.setQuiet(true)
local said = #H.chat
talkTo("QUEST_DETAIL", { id = 600, title = "Quietly" })
H.fire("QUEST_ACCEPTED", 600)
check(clicks[1] == "accept" and #H.chat == said, "quiet: accepted without a word")
done()
talkTo("QUEST_DETAIL", { id = 601, title = "Arena", pvp = true })
check(#clicks == 0 and #H.chat == said + 1 and last():find("yours to accept", 1, true), "quiet: still says what's yours")
done()
local quietItem
for _, it in ipairs(ns.UI.MenuItems()) do if it.text == "At quest givers" then quietItem = it.children[#it.children] end end
check(quietItem.text == "Only tell me when something needs me" and quietItem.isOn(), "quiet in the At quest givers menu too")
quietItem.run()
check(not ns.UI.quietOn(), "and off again from there")

-- 7. Off again.
SlashCmdList.CREWLOG("accept")
SlashCmdList.CREWLOG("turnin")
done()
talkTo("QUEST_DETAIL", { id = 500, title = "Late" })
check(#clicks == 0 and not G.acceptOn() and not G.turnInOn(), "turned off: nothing clicked")
SlashCmdList.CREWLOG("status")
check(table.concat(H.chat, "\n"):find("at quest givers: accept off · turn in off", 1, true), "/cl status shows them")

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

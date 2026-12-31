-- Plays a short session through the Crewlog addon and checks the SavedVariables it produces.
-- Also writes fixtures/generated/CrewlogDB*.lua, which the .NET parser tests read.
-- Run from the repo root: lua5.1 addon/tests/collector_test.lua
local H = dofile("addon/tests/harness.lua")
local st = H.state

local passed, failed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end
local function eventsOf(db, kind)
  local out = {}
  for _, e in ipairs(db.events) do if e.k == kind then out[#out + 1] = e end end
  return out
end

-- Starting state: two quests done, header + one quest in the log.
st.completed = { 4641, 3911 }
st.log = {}
st.log[1] = { header = "Valley of Trials" }
H.addQuest(788, "Cutting Teeth", 2, { { 5, 10, false, "monster" } })

-- An inbox from a previous sync acknowledging seq <= 2 for this character + old harvest.
Crewlog_Inbox = { schema = 1, generatedAt = st.time - 600, ack = { [st.guid] = 2 }, harvestAck = st.time - 700 }
CrewlogDB = {
  schema = 1, installId = "abc",
  chars = { [st.guid] = { seq = 3, completed = { 3911 }, log = {} } },
  events = {
    { c = st.guid, s = 1, t = 1, k = "ACCEPT", q = 4641 },
    { c = st.guid, s = 2, t = 2, k = "TURNIN", q = 4641 },
    { c = st.guid, s = 3, t = 3, k = "ACCEPT", q = 788 },
  },
  harvest = { quests = { [4641] = { t = st.time - 800, title = "old" }, [788] = { t = st.time - 100, title = "kept" } } },
}

local ns = H.load("Crewlog", { "Util.lua", "Sign.lua", "Store.lua", "Harvest.lua", "Collector.lua", "Runs.lua", "GuideData.lua", "Guides.lua", "Live.lua", "Crew.lua", "Next.lua", "Tooltips.lua", "Way.lua", "Vendor.lua", "Givers.lua", "Loot.lua", "Focus.lua", "Pins.lua", "Invites.lua", "Route.lua", "Arrow.lua", "UI.lua", "Bar.lua", "Core.lua" })
H.fire("ADDON_LOADED", "Crewlog")
H.fire("PLAYER_LOGIN")
local db = CrewlogDB

-- 1. load + prune + snapshot
check(#db.events == 1 and db.events[1].s == 3, "acked events pruned, unacked kept")
check(db.harvest.quests[4641] == nil and db.harvest.quests[788] ~= nil, "acked harvest pruned")
local rec = db.chars[st.guid]
check(rec.name == "Zarnokk" and rec.class == "ROGUE" and rec.race == "Troll" and rec.realmId == 6949 and rec.raceId == 8 and rec.classId == 4 and rec.sex == 3, "character attributes")
check(#rec.completed == 2 and rec.completed[1] == 3911 and rec.completed[2] == 4641, "completed list sorted from API")
check(rec.log[788] and rec.log[788].o[1].h == 5 and rec.log[0] == nil, "log snapshot skips headers")
check(rec.log[788].o[1].t == "Mottled Boar slain", "objective text kept without the counter")
check(ns.U.objectiveLabel("Goretusk Liver: 4/8") == "Goretusk Liver" and ns.U.objectiveLabel("Speak with Gornek") == "Speak with Gornek" and ns.U.objectiveLabel("") == nil, "objective label formats")
check(rec.seq == 3, "sequence continues from SavedVariables")

-- 2. accept a quest at an NPC (offer dialog first)
st.npcGuid = "Creature-0-58868-1-14556280-3143-82878CE44C"
st.dialogQuest, st.dialogTitle, st.dialogObjective = 97279, "Wayward Weapons", "Collect 6 Abandoned Training Weapons."
H.fire("QUEST_DETAIL", 0)
H.addQuest(97279, "Wayward Weapons", 2, { { 0, 6, false, "item" } })
H.fire("QUEST_ACCEPTED", 97279)
local acc = eventsOf(db, "ACCEPT")
check(#acc == 2 and acc[2].q == 97279 and acc[2].s == 4, "ACCEPT recorded with next seq")
local hv = db.harvest.quests[97279]
check(hv and hv.giver and hv.giver.npc == 3143 and hv.giver.map == 1411 and hv.giver.x == 0.4323, "quest giver harvested")
check(hv.lvl == 2 and hv.title == "Wayward Weapons", "harvest enriched on accept")

-- 3. objective progress
H.setObjective(788, 1, 6)
H.fire("QUEST_WATCH_UPDATE", 788)
H.flush()
H.setObjective(788, 1, 7)
H.fire("QUEST_LOG_UPDATE")
H.fire("QUEST_LOG_UPDATE")
H.advance(1)
local prog = eventsOf(db, "PROGRESS")
check(#prog == 2 and prog[1].h == 6 and prog[2].h == 7 and prog[2].n == 10, "PROGRESS via watch update and debounced log update")

-- 4. turn in, then the chained quest from the same NPC
H.setObjective(788, 1, 10)
H.fire("QUEST_WATCH_UPDATE", 788); H.flush()
st.dialogQuest, st.dialogTitle = 788, "Cutting Teeth"
H.fire("QUEST_COMPLETE")
H.removeQuest(788)
st.completed[#st.completed + 1] = 788
H.fire("QUEST_TURNED_IN", 788, 450, 0)
H.fire("QUEST_REMOVED", 788, false)
H.advance(1)
check(#eventsOf(db, "TURNIN") == 1 and #eventsOf(db, "ABANDON") == 0, "turn-in is not mistaken for abandon")
check(rec.completed[3] == 4641 or rec.completed[#rec.completed] == 4641, "completed still sorted")
local has788 = false
for _, v in ipairs(rec.completed) do if v == 788 then has788 = true end end
check(has788 and rec.log[788] == nil, "turned-in quest moved from log to completed")
check(db.harvest.quests[788].ender.npc == 3143, "turn-in NPC harvested")
local f = eventsOf(db, "PROGRESS")
check(f[#f].f == true and f[#f].h == 10, "final objective marks finished")

H.advance(5)
st.dialogQuest, st.dialogTitle = 790, "Sarkoth"
H.fire("QUEST_DETAIL", 0)
check(db.harvest.quests[790].after == 788, "chain hint: accepted right after turn-in at same NPC")

-- 5. abandon
H.fire("QUEST_ACCEPTED", 97279) -- duplicate accept is ignored
H.removeQuest(97279)
H.fire("QUEST_REMOVED", 97279, false)
H.advance(1)
local ab = eventsOf(db, "ABANDON")
check(#ab == 1 and ab[1].q == 97279, "abandon detected")

-- 6. level + zone
-- Map unknown at login (as on the real client): the first fix is stored silently, not a ZONE event.
rec.map = nil
st.map = 1411
H.fire("ZONE_CHANGED_NEW_AREA")
check(rec.map == 1411 and #eventsOf(db, "ZONE") == 0, "first map fix after login is not a zone change")
st.level = 2
H.fire("PLAYER_LEVEL_UP", 2)
st.map = 1412
H.fire("ZONE_CHANGED_NEW_AREA")
H.fire("ZONE_CHANGED_NEW_AREA")
check(#eventsOf(db, "LEVEL") == 1 and rec.level == 2, "level up")
check(#eventsOf(db, "ZONE") == 1 and rec.map == 1412, "zone change deduplicated")

-- 7. seq is gapless and strictly increasing
local okSeq = true
for i = 2, #db.events do if db.events[i].s ~= db.events[i - 1].s + 1 then okSeq = false end end
check(okSeq, "event sequence numbers are consecutive")

-- 8. Sync button: confirm popup, shift-click skips it, never reload in combat
local mm = _G.CrewlogMinimapButton
ns.UI.Sync(false)
check(H.popups[#H.popups] == "CREWLOG_SYNC" and H.reloads == 0, "click asks before reloading")
StaticPopupDialogs.CREWLOG_SYNC.OnAccept()
check(H.reloads == 1, "accepting the popup reloads (= sync)")
H.inCombat = true
ns.UI.Sync(true)
check(H.reloads == 1, "no reload in combat")
H.inCombat = false
H.fire("PLAYER_REGEN_ENABLED")
check(H.popups[#H.popups] == "CREWLOG_SYNC", "sync offered again after combat")
Crewlog_OnAddonCompartmentClick(nil, "LeftButton")
H.shift = true
Crewlog_OnAddonCompartmentClick(nil, "LeftButton")
check(H.reloads == 2, "shift-click in the addon compartment syncs without asking")
H.shift = false
GameTooltip.lines = {}
ns.UI.Tooltip(GameTooltip)
check(GameTooltip.lines[2] and GameTooltip.lines[2]:match("waiting to sync"), "tooltip shows pending updates")
SlashCmdList.CREWLOG("minimap")
check(db.ui.hideMinimap == true, "/cl minimap hides the button")
SlashCmdList.CREWLOG("minimap")
check(db.ui.hideMinimap == false, "/cl minimap shows it again")

-- 9. Journal crew from the Inbox
local me = ns.Collector.guid()
local inboxData = { generatedAt = 1, journals = {
  { title = "Tuesday crew", toons = {
    { guid = me, name = "Me", mine = true, quests = { { id = 789, title = "Sting", done = 0, total = 1 } } },
    { guid = "Player-1-BOB", name = "Brogg", owner = "Bob", level = 5, zone = "Durotar", updated = 1,
      quests = { { id = 789, title = "Sting of the Scorpid", done = 1, total = 1, ready = true }, { id = 790, title = "Sarkoth", done = 0, total = 1 } } },
  } },
  { title = "Alts", toons = { { guid = me, name = "Me", mine = true, quests = {} } } },
  { title = "Raid", toons = { { guid = "Player-1-BOB", name = "Brogg", quests = {} } } },
} }
local mates = ns.Crew.mates(inboxData, me)
check(#mates == 1 and mates[1].name == "Brogg", "crew excludes the toon you play and duplicates across journals")
check(#ns.Crew.mates(inboxData, "Player-1-ALT") == 0, "a toon in none of the journals has no crew")
check(#ns.Crew.mates({ journals = { { toons = { { guid = "Player-1-ZED", name = "Zed" } } } } }, me) == 0,
  "journals this toon isn't in don't count")
check(#ns.Crew.onQuest(inboxData, me, 789) == 1, "who else is on a quest")
local text = table.concat(ns.Crew.lines(inboxData, me, { [789] = true }), "\n")
check(text:find("Sting of the Scorpid", 1, true) and text:find("you too", 1, true), "crew window marks shared quests")
check(text:find("Nobody else", 1, true), "journal without others says so")
check(ns.Crew.lines(nil, me, {})[1]:find("not in a journal", 1, true), "no inbox: explains what to do")
_G.Crewlog_Inbox = inboxData
GameTooltip.lines = {}
ns.UI.Tooltip(GameTooltip)
local tip = table.concat(GameTooltip.lines, "\n")
check(tip:find("Crew", 1, true) and tip:find("Brogg", 1, true), "tooltip lists the crew")
SlashCmdList.CREWLOG("crew")
check(_G.CrewlogCrewFrame ~= nil, "/cl opens the crew window")
_G.Crewlog_Inbox = nil

-- 10. slash command does not error
H.chat = {}
SlashCmdList.CREWLOG("status")
local out = table.concat(H.chat, "\n")
check(#H.chat >= 4 and out:find("quests done", 1, true) and out:find("Crew data from the app: ", 1, true)
  and not out:find("seq", 1, true), "/cl status: settings and sync state, no internals: " .. out)
H.chat = {}
SlashCmdList.CREWLOG("debug")
out = table.concat(H.chat, "\n")
check(out:find("seq", 1, true) and out:find("harvested", 1, true) and out:find("live messages", 1, true) and out:find("event echo on", 1, true),
  "/cl debug: the internals, and the event echo")
SlashCmdList.CREWLOG("debug")
H.chat = {}
SlashCmdList.CREWLOG("help")
out = table.concat(H.chat, "\n")
check(#H.chat > 10 and out:find("/cl status", 1, true) and out:find("/cl quiet", 1, true) and out:find("Shift-click the compass", 1, true),
  "/cl help: one command per line")
H.chat = {}
SlashCmdList.CREWLOG("frobnicate")
check(#H.chat == 1 and H.chat[1]:find("Unknown command: frobnicate.", 1, true) and H.chat[1]:find("/cl help", 1, true), "an unknown word: one line")

st.map, st.pos = 1411, { 0.4323, 0.6871 }
H.fire("PLAYER_LEAVING_WORLD")
do
  local p = db.chars[st.guid].pos
  check(p and p.map == 1411 and p.x == 43.2 and p.y == 68.7, "position saved for the route map (0-100)")
end
st.pos = nil   -- the game often has no position left by the time it saves
H.fire("PLAYER_LEAVING_WORLD")
do
  local p = db.chars[st.guid].pos
  check(p and p.x == 43.2 and p.y == 68.7, "the last position taken stays when the game can't say at save time")
end
do
  -- What an NPC offers (gossip window, then a quest-only greeting): kept per NPC for the website.
  st.npcGuid = "Creature-0-1-1-1-3143-0000000001"
  C_GossipInfo = { GetAvailableQuests = function() return { { questID = 790 }, { questID = 804 } } end,
    GetOptions = function() return { {} } end, GetActiveQuests = function() return {} end, ForceGossip = function() return false end }
  H.fire("GOSSIP_SHOW")
  local o = db.harvest.offers[3143]
  check(o and o.g == st.guid and o.q[1] == 790 and o.q[2] == 804 and o.l and o.t, "gossip: the quests an NPC offers, per NPC")
  st.npcGuid = "Creature-0-1-1-1-3287-0000000002"
  GetNumAvailableQuests = function() return 1 end
  GetAvailableQuestInfo = function(i) return false, 0, false, false, 5441 end
  H.fire("QUEST_GREETING")
  check(db.harvest.offers[3287] and db.harvest.offers[3287].q[1] == 5441, "greeting: the quests it lists")
  GetAvailableQuestInfo = function(i) error("no such API") end
  st.npcGuid = "Creature-0-1-1-1-9999-0000000003"
  H.fire("QUEST_GREETING")
  check(db.harvest.offers[9999] == nil, "greeting without quest ids: nothing noted")
  GetNumAvailableQuests, GetAvailableQuestInfo, C_GossipInfo = nil, nil, nil
  st.npcGuid = nil
end
do
  local rec = db.chars[st.guid]
  check(rec.skills == nil, "no profession API in the game: skills stay unknown")
  -- Professions (retail API): first profession, second none, fishing, cooking; the skill line id comes along.
  local info = { [5] = { "Herbalism", 1, 37, 75, 0, 0, 182 }, [9] = { "Fishing", 1, 12, 75, 0, 0, 356 },
                 [10] = { "Cooking", 1, 1, 75, 0, 0, nil } }
  GetProfessions = function() return nil, nil, nil, nil, nil end
  GetProfessionInfo = function(ix) return unpack(info[ix]) end
  H.fire("PLAYER_LEAVING_WORLD")
  check(rec.skills == nil, "skill lines not loaded yet: no 'none' saved")
  GetProfessions = function() return 5, nil, nil, 9, 10 end
  H.fire("PLAYER_LEAVING_WORLD")
  local sk = rec.skills
  check(sk and sk[182].r == 37 and sk[182].m == 75 and sk[356].r == 12 and sk[185] and sk[185].r == 1,
    "professions saved by skill line id (by name when the game gives none)")
  GetProfessions = function() error("boom") end
  H.fire("PLAYER_LEAVING_WORLD")
  check(rec.skills == sk, "a failing profession API keeps the last skills")
  GetProfessions = function() return nil, nil, nil, nil, nil end
  H.fire("PLAYER_LEAVING_WORLD")
  check(rec.skills == sk, "an empty answer at a reload keeps the last skills")
  check(ns.Collector.skillsLine():find("none read"), "debug line: what the game answers")
  H.fire("SKILL_LINES_CHANGED")
  check(rec.skills and next(rec.skills) == nil, "the game saying the lines changed: an empty list counts")
  GetProfessions = function() return 5, nil, nil, 9, 10 end
  H.fire("SKILL_LINES_CHANGED")
  check(ns.Collector.skillsLine():find("Herbalism 37/75"), "debug line names the professions")
end
H.fire("PLAYER_LOGOUT")

-- Guides (0.9.43+): known recipes (asked of the game, and read from the profession window) and the guide items with you.
do
  local known = { [7751] = true }
  IsPlayerSpell = function(id) return known[id] == true end
  local bags = { [6256] = 0, [6532] = 15, [8932] = 20 }
  GetItemCount = function(id) return bags[id] or 0 end
  IsEquippedItem = function(id) return id == 6256 end
  ns.Guides.note()
  check(rec.recipes and #rec.recipes == 1 and rec.recipes[1] == 7751, "a guide recipe the game says the toon knows")
  check(rec.items[6256] == 1 and rec.items[6532] == 15 and rec.items[8932] == 20 and rec.items[12207] == nil, "guide items: worn pole, baubles, cheese")
  C_TradeSkillUI = {
    GetAllRecipeIDs = function() return { 2538, 2540, 9999 } end,
    GetRecipeInfo = function(id) return { learned = id ~= 9999 } end,
  }
  H.fire("TRADE_SKILL_SHOW"); H.advance(2)
  check(#rec.recipes == 3 and rec.recipes[1] == 2538 and rec.recipes[3] == 7751, "the profession window adds what it lists as learned")
  C_TradeSkillUI = nil
  H.fire("LEARNED_SPELL_IN_TAB"); H.advance(2)
  check(#rec.recipes == 3, "recipes seen in the window are kept after it closes")
  bags[12207] = 12
  H.fire("BAG_UPDATE_DELAYED"); H.advance(3)
  check(rec.items[12207] == 12, "bags changing counts again")
  check(ns.Guides.debugLine():find("3 recipe"), "debug line")
  IsPlayerSpell, GetItemCount, IsEquippedItem = nil, nil, nil
end

-- Fixtures for the .NET parser (two serializer styles).
os.execute("mkdir -p fixtures/generated")
H.writeSavedVariables("fixtures/generated/CrewlogDB.lua", "CrewlogDB", db, false)
H.writeSavedVariables("fixtures/generated/CrewlogDB.indexcomments.lua", "CrewlogDB", db, true)

-- Dungeon runs: in, a boss, a reload inside (same run), out; logged out inside and back in outside, the run ended
-- when the toon was last seen.
do
  local inside = nil
  IsInInstance = function() if inside then return true, "party" end return false, "none" end
  GetInstanceInfo = function() return "The Deadmines", "party", 1, "Normal", 5, 0, false, inside end
  H.group.members = { { "Player-1-2", "Mate" } }
  inside = 36
  H.fire("PLAYER_ENTERING_WORLD")
  local ins = eventsOf(db, "INST_IN")
  check(#ins == 1 and ins[1].m == 36 and ins[1].n == 5 and ins[1].h == 2 and rec.inst == 36, "INST_IN with instance, size, group")
  H.fire("ENCOUNTER_END", 1144, "Edwin VanCleef", 1, 2, 1)
  local boss = eventsOf(db, "BOSS")
  check(#boss == 1 and boss[1].m == 36 and boss[1].o == 1144 and boss[1].f == true and boss[1].h == 2, "BOSS kill recorded")
  check(boss[1].d == "Edwin VanCleef", "BOSS carries the boss's name")
  local function chatHas(t) for _, m in ipairs(H.chat) do if m:find(t, 1, true) then return true end end return false end
  check(not chatHas("enemy nameplates are off"), "no reminder before the game has settled")
  local cvars = { nameplateShowEnemies = "0" }
  GetCVar = function(k) return cvars[k] end
  H.advance(4)
  check(chatHas("enemy nameplates are off"), "reminder when enemy nameplates are off")
  local function reminders() local n = 0 for _, m in ipairs(H.chat) do if m:find("so the run log sees", 1, true) then n = n + 1 end end return n end
  SlashCmdList.CREWLOG("plates")
  check(db.ui.noPlateHint == true and not ns.Runs.hintOn(), "/cl plates turns the reminder off")
  SlashCmdList.CREWLOG("plates")
  check(db.ui.noPlateHint == nil, "and on again")
  cvars.nameplateShowEnemies = "1"
  check(ns.Runs.platesOn() == true, "nameplates on read from the game's setting")
  GetCVar = nil
  check(ns.Runs.platesOn() == nil and reminders() == 1, "no setting to read: no reminder")
  local grp = eventsOf(db, "GROUP")
  check(#grp == 1 and grp[1].h == 2 and grp[1].m == 36 and grp[1].d:find("Player%-1%-2~Mate~ROGUE"), "GROUP on the way in")
  H.fire("GROUP_ROSTER_UPDATE"); H.advance(3)
  check(#eventsOf(db, "GROUP") == 1, "the same group isn't logged again")
  H.group.members = { { "Player-1-2", "Mate" }, { "Player-1-3", "Pug" } }
  H.fire("GROUP_ROSTER_UPDATE"); H.advance(3)
  grp = eventsOf(db, "GROUP")
  check(#grp == 2 and grp[2].h == 3 and grp[2].d:find("Pug"), "GROUP again when someone joins inside")

  -- deaths seen on units: a mob as a nameplate dies (once, however many tokens show it), a friendly one doesn't count,
  -- a groupmate dies (once until alive again), a stranger doesn't
  local units, dead, friend = {}, {}, {}
  local realGuid, realName = UnitGUID, UnitName
  UnitGUID = function(u) return units[u] and units[u][1] or realGuid(u) end
  UnitName = function(u) return units[u] and units[u][2] or realName(u) end
  UnitIsDead = function(u) return dead[UnitGUID(u) or ""] or false end
  UnitIsFriend = function(_, u) return friend[UnitGUID(u) or ""] or false end
  units.nameplate1 = { "Creature-0-5000-36-4242-639-0000ABCDEF", "Defias Pirate" }
  units.target = units.nameplate1
  units.nameplate2 = { "Creature-0-5000-36-4242-123-0000000001", "Escort" }
  units.nameplate3 = { "Player-9-9", "Stranger" }
  friend["Creature-0-5000-36-4242-123-0000000001"] = true
  H.fire("UNIT_HEALTH", "nameplate1")
  check(#eventsOf(db, "KILL") == 0, "a mob still alive isn't a kill")
  dead["Creature-0-5000-36-4242-639-0000ABCDEF"] = true
  dead["Creature-0-5000-36-4242-123-0000000001"] = true
  dead["Player-9-9"] = true
  H.fire("UNIT_HEALTH", "nameplate1"); H.fire("UNIT_HEALTH", "target"); H.fire("UNIT_HEALTH", "nameplate2")
  H.fire("UNIT_HEALTH", "nameplate3")
  local kills = eventsOf(db, "KILL")
  check(#kills == 1 and kills[1].o == 639 and kills[1].d == "4242-0000ABCDEF~Defias Pirate" and kills[1].m == 36, "KILL: npc id, spawn, name")
  dead["Player-1-3"] = true
  H.fire("UNIT_HEALTH", "party2"); H.fire("UNIT_FLAGS", "party2")
  local deaths = eventsOf(db, "DEATH")
  check(#deaths == 1 and deaths[1].d == "Player-1-3~Pug", "DEATH once, only for the group")
  dead["Player-1-3"] = nil; H.fire("UNIT_HEALTH", "party2")
  dead["Player-1-3"] = true; H.fire("UNIT_HEALTH", "party2")
  check(#eventsOf(db, "DEATH") == 2, "dying again after a res is another death")
  UnitIsDead = function() error("secret value") end
  H.fire("UNIT_HEALTH", "party1")
  check(#eventsOf(db, "DEATH") == 2, "a unit the game won't tell about breaks nothing")
  UnitGUID, UnitName, UnitIsDead, UnitIsFriend = realGuid, realName, nil, nil

  -- loot and rolls, read by the game's own strings
  LOOT_ITEM = "%s receives loot: %s."
  LOOT_ITEM_MULTIPLE = "%s receives loot: %sx%d."
  LOOT_ITEM_SELF = "You receive loot: %s."
  LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
  LOOT_ROLL_ROLLED_NEED = "Need Roll - %d for %s by %s"
  LOOT_ROLL_GREED = "%s has selected Greed for: %s"
  LOOT_ROLL_WON = "%s won: %s"
  LOOT_ROLL_YOU_WON = "You won: %s"
  LOOT_ROLL_PASSED_SELF = "You passed on: %s"
  RANDOM_ROLL_RESULT = "%s rolls %d (%d-%d)"
  local link = "|cff0070dd|Hitem:5191:0:0:0|h[Cruel Barb]|h|r"
  H.fire("CHAT_MSG_LOOT", "Pug receives loot: " .. link .. ".")
  H.fire("CHAT_MSG_LOOT", "You receive loot: |cff9d9d9d|Hitem:2589:0|h[Linen Cloth]|h|rx3.")
  H.fire("CHAT_MSG_LOOT", "Need Roll - 87 for " .. link .. " by Mate")
  H.fire("CHAT_MSG_LOOT", "Mate has selected Greed for: " .. link)
  H.fire("CHAT_MSG_LOOT", "You passed on: " .. link)
  H.fire("CHAT_MSG_LOOT", "Mate won: " .. link)
  H.fire("CHAT_MSG_LOOT", "Something new happened to " .. link)
  H.fire("CHAT_MSG_SYSTEM", "Pug rolls 42 (1-100)")
  local loot = eventsOf(db, "LOOT")
  check(#loot == 2 and loot[1].o == 5191 and loot[1].h == 1 and loot[1].d == "Player-1-3~Pug~Cruel Barb~3", "LOOT: who, item, quality")
  check(loot[2].o == 2589 and loot[2].h == 3 and loot[2].d == "Player-6949-0A1B2C3D~Zarnokk~Linen Cloth~0", "LOOT: own, with a count")
  local rolls = eventsOf(db, "ROLL")
  check(#rolls == 5, "five roll lines")
  check(rolls[1].d == "rneed~Player-1-2~Mate~87" and rolls[1].o == 5191, "rolled need with the number")
  check(rolls[2].d == "greed~Player-1-2~Mate~" and rolls[3].d == "pass~Player-6949-0A1B2C3D~Zarnokk~", "selected greed, own pass")
  check(rolls[4].d == "won~Player-1-2~Mate~", "who won")
  check(rolls[5].d == "random~Player-1-3~Pug~42~1~100", "/roll")
  local odd = eventsOf(db, "LOOTMSG")
  check(#odd == 1 and odd[1].d:find("Something new"), "a loot line we can't read is kept")
  check(ns.Runs.debugLine():find("deaths no"), "debug line says what the game has")

  H.fire("PLAYER_ENTERING_WORLD")
  check(#eventsOf(db, "INST_IN") == 1, "a reload inside goes on with the same run")
  inside = nil
  H.fire("PLAYER_ENTERING_WORLD")
  local outs = eventsOf(db, "INST_OUT")
  check(#outs == 1 and outs[1].m == 36 and rec.inst == nil, "INST_OUT on the way out")
  inside = 36
  H.fire("PLAYER_ENTERING_WORLD")
  rec.lastSeen = 12345
  inside = nil
  ns.Collector.start(db)
  outs = eventsOf(db, "INST_OUT")
  check(#outs == 2 and outs[2].t == 12345, "logged out inside, back in outside: out when last seen")
  H.group.members = {}
  IsInInstance, GetInstanceInfo = nil, nil
end

print(string.format("%d passed, %d failed · %d events, seq %d, harvest %d quests",
  passed, failed, #db.events, rec.seq, (function() local n = 0 for _ in pairs(db.harvest.quests) do n = n + 1 end return n end)()))
if failed > 0 then os.exit(1) end

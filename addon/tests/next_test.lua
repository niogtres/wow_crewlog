-- M5 in game: the Next up tab (Next.lua) and crew lines on quest tooltips (Tooltips.lua).
-- Run from the repo root: lua5.1 addon/tests/next_test.lua
local H = dofile("addon/tests/harness.lua")
local st = H.state

local passed, failed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end

st.completed = { 788 }
st.log = { { header = "Durotar" } }
H.addQuest(789, "Sting of the Scorpid", 3, { { 2, 10, false, "item", "Scorpid Worker Tail" } })
st.map = 1411 -- Durotar
CrewlogDB = nil

local ns = H.load("Crewlog", { "Util.lua", "Sign.lua", "Store.lua", "Harvest.lua", "Collector.lua", "Runs.lua", "GuideData.lua", "Guides.lua", "Live.lua", "Crew.lua", "Next.lua", "Tooltips.lua", "Way.lua", "Vendor.lua", "Givers.lua", "Loot.lua", "Focus.lua", "Pins.lua", "Invites.lua", "Route.lua", "Arrow.lua", "UI.lua", "Bar.lua", "Core.lua" })
H.fire("ADDON_LOADED", "Crewlog")
H.fire("PLAYER_LOGIN")
H.advance(1)
local me = st.guid

Crewlog_Inbox = {
  generatedAt = st.time,
  next = {
    { guid = me, area = 215, uiMap = 1412, zone = "Mulgore", quests = { { id = 743, title = "Dangers of the Windfury", level = 8 } } },
    { guid = me, area = 14, uiMap = 1411, zone = "Durotar", quests = {
      { id = 788, title = "Cutting Teeth", level = 2 },
      { id = 789, title = "Sting of the Scorpid", level = 3 },
      { id = 792, title = "Vile Familiars", level = 4, soon = true, why = "unlocks 1 more", giver = "Zureetha Fargaze · Durotar (42.9, 69.2)" },
    } },
    { guid = "Player-1-SOMEONEELSE", area = 14, uiMap = 1411, zone = "Durotar", quests = { { id = 1, title = "Not mine", level = 1 } } },
  },
  journals = {
    { title = "Tuesday crew",
      toons = {
        { guid = "Player-1-BROGG", name = "Brogg", quests = { { id = 789, title = "Sting of the Scorpid", done = 1, total = 3 } } },
        { guid = "Player-1-ASHKA", name = "Ashka", doneIds = { 788, 789 }, quests = {} },
        { guid = me, name = "Zarnokk", mine = true, quests = {} },
      },
      together = { { id = 790, title = "Sarkoth", level = 5, who = "Brogg, Ashka", giver = "Hana'zua" } },
      instep = {
        { guid = me, kind = "handin", id = 4641, title = "Your Place In The World", level = 1, where = "Kaltunk · Durotar (43.3, 68.5)", goal = "for Cutting Teeth with Brogg" },
        { guid = me, kind = "pickup", id = 789, title = "Sting of the Scorpid", level = 3, goal = "with Brogg" },
        { guid = me, kind = "level", id = 805, title = "Report to Sen'jin Village", level = 99, goal = "for Report to Sen'jin Village with Brogg" },
        { guid = "Player-1-BROGG", kind = "pickup", id = 1, title = "Brogg's own step", level = 1 },
      },
      route = { map = 1411, zone = "Durotar", stops = {
        { n = 1, x = 42.9, y = 69.2, place = "Zureetha Fargaze", tasks = { "Pick up Vile Familiars (Brogg)" } },
        { n = 2, x = 45.1, y = 56.0, place = "Vile Familiar", tasks = { "Vile Familiar for Vile Familiars (Brogg, Ashka)" } },
      } } },
    { title = "Other toon's journal",                            -- this toon isn't in it: no route choice
      toons = { { guid = "Player-1-BROGG", name = "Brogg", quests = {} }, { guid = "Player-1-MYALT", name = "Alt", mine = true, quests = {} } },
      route = { map = 1411, zone = "Durotar", stops = { { n = 1, x = 50, y = 50, place = "Somewhere", tasks = { "x" } } } } },
  },
}

-- 1. Next up for the zone you're in, checked against your log right now.
local text = table.concat(ns.Next.currentLines(me), "\n")
check(text:find("Next up in Durotar", 1, true), "Next up picks the zone you're in")
check(text:find("Cutting Teeth  done", 1, true), "a quest you've finished since shows as done")
check(text:find("Sting of the Scorpid  in your log", 1, true), "a quest you've accepted since shows as in your log")
check(text:find("Vile Familiars", 1, true) and text:find("soon", 1, true) and text:find("Zureetha Fargaze", 1, true) and text:find("unlocks 1 more", 1, true),
  "open suggestions show level, soon, giver and why")
check(not text:find("Not mine", 1, true), "only this toon's suggestions")
check(text:find("Get in step", 1, true) and text:find("Tuesday crew", 1, true), "Get in step comes with the journal's name")
check(text:find("Hand in Your Place In The World", 1, true) and text:find("Kaltunk", 1, true) and text:find("for Cutting Teeth with Brogg", 1, true),
  "a step shows what, where and what it leads to")
check(text:find("✓ Pick up Sting of the Scorpid", 1, true), "a step done since the sync (picked up) shows as done")
check(text:find("Reach level 99", 1, true), "a level step")
check(not text:find("Brogg's own step", 1, true), "only this toon's steps")
check(text:find("Get in step", 1, true) < text:find("Next up in Durotar", 1, true), "Get in step comes first")
check(ns.Next.stepsLeft(Crewlog_Inbox, me) == 2, "two steps left for the tooltip")
check(text:find("Pick up together", 1, true) and text:find("Sarkoth", 1, true) and text:find("Brogg, Ashka", 1, true), "journal pick-ups listed")

st.map = 9999
text = table.concat(ns.Next.currentLines(me), "\n")
check(text:find("Next up in Mulgore", 1, true) and text:find("where your quests are", 1, true), "elsewhere: falls back to the first zone and says so")

local saved = Crewlog_Inbox
Crewlog_Inbox = { journals = {} }
check(ns.Next.currentLines(me)[1]:find("No suggestions", 1, true), "no data yet: explains what to do")
Crewlog_Inbox = saved

-- 2. Tooltip lines: who else is on it (with progress) and who has done it; live party first.
ns.Live.peers["Player-1-CARL"] = { name = "Carl", classId = 1, at = st.time, quests = { [789] = { title = "Sting of the Scorpid", o = { { h = 7, n = 10 } } } } }
local tip = ns.Tooltips.lines(789, me)
check(#tip == 3, "three crewmates on/through Sting (got " .. #tip .. ")")
check(tip[1]:find("Carl", 1, true) and tip[1]:find("7/10", 1, true) and tip[1]:find("live", 1, true), "live party member first, with progress")
check(tip[2]:find("Brogg 1/3", 1, true), "journal crewmate with progress")
check(tip[3]:find("Ashka", 1, true) and tip[3]:find("done", 1, true), "crewmate who has done it")
check(#ns.Tooltips.lines(4641, me) == 0, "nobody: no lines")
ns.Live.peers["Player-1-CARL"] = nil
check(#ns.Tooltips.lines(789, "Player-1-OTHER") == 0, "a toon in none of the journals sees no journal crew")
-- The crew lines can be turned off (on unless turned off), and back on.
do
  local added = 0
  local tt = { AddLine = function() added = added + 1 end, Show = function() end }
  check(ns.Tooltips.on(), "crew on quest tooltips: on to start with")
  ns.Tooltips.add(tt, 789, me)
  check(added > 0, "crew on quest tooltips: lines added while on")
  ns.Tooltips.setOn(false); added = 0
  ns.Tooltips.add(tt, 789, me)
  check(added == 0 and CrewlogDB.ui.tooltips == false, "crew on quest tooltips: nothing added once turned off")
  ns.Tooltips.setOn(true)
  check(ns.Tooltips.on() and CrewlogDB.ui.tooltips == nil, "crew on quest tooltips: back on")
end
ns.Live.peers["Player-1-CARL"] = { name = "Carl", classId = 1, at = st.time, quests = { [789] = { title = "Sting of the Scorpid", o = { { h = 7, n = 10 } } } } }

-- A party member who has gone quiet: how long ago instead of "(live)".
ns.Live.peers["Player-1-CARL"].at = st.time - 300
tip = ns.Tooltips.lines(789, me)
check(tip[1]:find("last seen 5 min ago", 1, true) and not tip[1]:find("(live)", 1, true), "gone quiet: last seen, not live: " .. tip[1])
ns.Live.peers["Player-1-CARL"].at = st.time - 60
check(ns.Tooltips.lines(789, me)[1]:find("(live)", 1, true), "within two heartbeats: still live")
ns.Live.peers["Player-1-CARL"].at = st.time
-- Journal progress says how old it is.
Crewlog_Inbox.journals[1].toons[1].updated = st.time - 7200
tip = ns.Tooltips.lines(789, me)
check(tip[2]:find("Brogg 1/3 objectives", 1, true) and tip[2]:find("2 h ago", 1, true), "journal progress with the age of the sync: " .. tip[2])
Crewlog_Inbox.journals[1].toons[1].updated = nil
-- One wording for progress everywhere.
local P = ns.U.progressText
check(P({ o = { { h = 3, n = 8 } } }) == "3/8" and P({ o = { { h = 8, n = 8 }, { h = 1, n = 2 }, { h = 0, n = 1 } } }) == "1/3 objectives"
  and P({ done = 2, total = 3 }) == "2/3 objectives" and P({ done = 0, total = 1 }) == "0/1 objective"
  and P({ ready = true, o = {} }):find("ready to turn in", 1, true) and P({ done = 3, total = 3, ready = true }):find("ready to turn in", 1, true)
  and P({ o = {} }) == "on it", "progress text: one objective, several, ready")

-- 3. The hook adds them to quest-link tooltips.
GameTooltip.lines = {}
GameTooltip:SetHyperlink("quest:789:3")
local joined = table.concat(GameTooltip.lines, "\n")
check(joined:find("Crewlog", 1, true) and joined:find("Brogg 1/3", 1, true), "quest link tooltip gets the crew lines")
GameTooltip.lines = {}
GameTooltip:SetHyperlink("item:6948")
check(#GameTooltip.lines == 0, "other links untouched")

-- 4. Commands: /cl and /crewlog, /cl next opens the Next tab.
check(SLASH_CREWLOG1 == "/cl" and SLASH_CREWLOG2 == "/crewlog", "slash commands /cl and /crewlog")
st.map = 1411
SlashCmdList.CREWLOG("next")
local win = _G.CrewlogCrewFrame
check(win and win.text and win.text.text and win.text.text:find("Next up in Durotar", 1, true), "/cl next opens the window on Next up")
SlashCmdList.CREWLOG("")
check(win.text.text:find("Tuesday crew", 1, true), "/cl switches to the crew tab")

-- 5. Clicking the compass opens a menu with everything /cl can do.
local db = CrewlogDB
local items = ns.UI.MenuItems()
local names = {}
for _, it in ipairs(items) do names[#names + 1] = it.text end
check(table.concat(names, ",") == "Sync now,Crew window,Next up,Route on map,Crew,At vendors,At quest givers,Invites only from people I know,Quest tracker: this zone,Safer loot rolls,Bag pins,Hotbar,Hide minimap button", "menu items: " .. table.concat(names, ","))
local kind, frame = ns.UI.Menu(UIParent)                       -- no MenuUtil in the harness: our own menu
-- A row of the fallback menu by its label (headings and notes have no item to run).
local function row(f, text, any)
  for i = 1, f.count do
    local b = f.buttons[i]
    if b.label.text:find(text, 1, true) and (any or b.scripts.OnClick) then return b end
  end
end
check(kind == "own" and frame and row(frame, "Route on map", true) and not row(frame, "Route on map")
  and row(frame, "Crewmates in your group running Crewlog", true) and row(frame, "Hold Shift as you talk", true),
  "fallback menu keeps each submenu's name and titles as headings")
check(#ns.Route.journals() == 1 and ns.Route.journals()[1].title == "Tuesday crew", "only journals this toon is in offer a route")
check(row(frame, "Tuesday crew") and row(frame, "Tuesday crew").label.text:find("2 stops in Durotar", 1, true),
  "fallback menu offers the journal's route")
GameTooltip.lines = {}
row(frame, "Sync now").scripts.OnEnter(row(frame, "Sync now"))
check(table.concat(GameTooltip.lines, "\n"):find("Reloads your UI", 1, true), "fallback menu: a hint shows on hover")
row(frame, "Tuesday crew").scripts.OnClick()
check(db.ui.route == "Tuesday crew" and ns.Route.current() and #ns.Route.current().stops == 2, "picking a journal shows its route")
check(H.chat[#H.chat]:find("2 stop(s) in Durotar", 1, true), "says where the route is")
local clear = ns.UI.RouteItem().children
check(clear[#clear].text == "Clear route", "Clear route offered once a route is shown")
clear[#clear].run()
check(db.ui.route == nil and ns.Route.current() == nil, "Clear route takes it off the map")
frame = select(2, ns.UI.Menu(UIParent))
row(frame, "Crewmate colours").scripts.OnClick()
check(db.ui.colors == true and H.chat[#H.chat]:find("crewmate colours on", 1, true), "menu toggles crewmate colours and says so")
local said = #H.chat
SlashCmdList.CREWLOG("colors")
check(not db.ui.colors and #H.chat == said + 1 and H.chat[#H.chat]:find("crewmate colours off", 1, true), "/cl colors says it once, the same way")
SlashCmdList.CREWLOG("colors")
frame = select(2, ns.UI.Menu(UIParent))
row(frame, "Sync now").scripts.OnClick()
check(H.reloads == 1, "menu Sync now reloads straight away")
local built, tips = {}, {}
-- An element description as the game's menu returns it: hints go in as tooltips.
local function element(text)
  return { SetTooltip = function(_, fn)
    local lines = {}
    GameTooltip_SetTitle = function(_, t) lines[#lines + 1] = t end
    GameTooltip_AddNormalLine = function(_, t) lines[#lines + 1] = t end
    fn({}, nil)
    GameTooltip_SetTitle, GameTooltip_AddNormalLine = nil, nil
    tips[text] = table.concat(lines, " | ")
  end }
end
MenuUtil = { CreateContextMenu = function(_, gen)
  gen(nil, { CreateTitle = function(_, t) built[#built + 1] = "title:" .. t end,
             CreateButton = function(_, t) built[#built + 1] = "button:" .. t
               local sub = element(t)
               sub.CreateRadio = function(_, r, isOn) built[#built + 1] = "radio:" .. r .. ":" .. tostring(isOn()) end
               sub.CreateTitle = function(_, t2) built[#built + 1] = "subtitle:" .. t2 end
               sub.CreateDivider = function() built[#built + 1] = "divider" end
               sub.CreateCheckbox = function(_, t2, isOn) built[#built + 1] = "subcheck:" .. t2 .. ":" .. tostring(isOn()) return element(t2) end
               sub.CreateButton = function(_, b) built[#built + 1] = "sub:" .. b return element(b) end
               return sub end,
             CreateCheckbox = function(_, t, isOn) built[#built + 1] = "check:" .. t .. ":" .. tostring(isOn()) return element(t) end })
end }
check(ns.UI.Menu(UIParent) == "native", "the game's own menu when it exists")
check(built[1] == "title:Crewlog" and built[3] == "button:Crew window" and built[5] == "button:Route on map"
  and built[6] == "subtitle:Show" and built[7]:find("^radio:Tuesday crew .*2 stops in Durotar.*:false$")
  and built[8] == "button:Crew" and built[9] == "subtitle:With your crew" and built[10] == "subcheck:Crew on quest tooltips:true"
  and built[11] == "subcheck:Upload my crew's progress:false" and built[12] == "subtitle:Crewmates in your group running Crewlog"
  and built[13] == "subcheck:Crewmate colours:true" and built[14] == "subcheck:Markers over crewmates:false",
  "native menu: title, buttons, route and crew submenus, checkboxes with state: " .. table.concat(built, ","))
check(tips["Sync now"] and tips["Sync now"]:find("Reloads your UI", 1, true), "native menu: Sync now says it reloads the UI")
check(tips["Markers over crewmates"] and tips["Markers over crewmates"]:find("friendly nameplates", 1, true), "native menu: markers say they turn on friendly nameplates")
check(tips["Upload my crew's progress"] and tips["Only tell me when something needs me"] and tips["Crew"], "native menu: checkboxes and submenus carry their hints")
MenuUtil = nil

-- The toon's own route ("Just me", the toon page's map) comes first; another toon's own route isn't offered.
Crewlog_Inbox.routes = {
  [me] = { map = 1411, zone = "Durotar", stops = {
    { n = 1, x = 51.2, y = 40.8, place = "Gornek", tasks = { "Turn in Your Place" } },
    { n = 2, x = 44.0, y = 60.0, place = "Sarkoth", tasks = { "Sarkoth for Sarkoth" } },
    { n = 3, x = 42.9, y = 69.2, place = "Zureetha Fargaze", tasks = { "Pick up Vile Familiars" } },
  } },
  ["Player-1-MYALT"] = { map = 1412, zone = "Mulgore", stops = { { n = 1, x = 50, y = 50, place = "Bloodhoof", tasks = { "x" } } } },
}
local routes = ns.Route.journals()
check(#routes == 2 and routes[1].title == "Just me" and routes[1].key == ns.Route.SOLO and routes[2].title == "Tuesday crew",
  "own route first, then the journals")
local item = ns.UI.RouteItem().children[2]
check(item.text == "Just me" and item.hint == "3 stops in Durotar" and not item.isOn(), "menu offers Just me")
item.run()
check(db.ui.route == ns.Route.SOLO and #ns.Route.current().stops == 3, "Just me shows the toon's own route")
check(H.chat[#H.chat]:find("Your own route is on your map: 3 stop(s) in Durotar", 1, true), "says it's your own route")
check(ns.UI.RouteItem().children[2].isOn(), "Just me ticked while shown")
ns.Route.reached()
ns.UI.RouteItem().children[2].run()
check(db.ui.route == ns.Route.SOLO and select(2, ns.Route.target()) == 2, "picking the route shown again keeps it, and where you are on it")
local function routeOptions() for _, c in ipairs(ns.UI.RouteItem().children) do if c.title == "Options" then return true end end return false end
check(routeOptions(), "options while a route is shown")
local soloRoutes = Crewlog_Inbox.routes
Crewlog_Inbox.routes = nil
check(db.ui.route == ns.Route.SOLO and ns.Route.current() == nil and not routeOptions(), "no options while the picked route has none to show")
Crewlog_Inbox.routes = soloRoutes
ns.Route.clear()
Crewlog_Inbox.routes = nil
check(#ns.Route.journals() == 1, "no own route without one from the app")

-- Three stops at a time: the way to each along the ground where the app sent a path (a flight is its own line),
-- straight from the stop before where it didn't, nothing to the first without one.
local five = {
  { n = 1, x = 10, y = 10, place = "One", path = { { 5, 5, 10, 10 } } },
  { n = 2, x = 30, y = 10, place = "Two", path = { { 10, 10, 20, 15, 30, 10 }, { 12, 12, 28, 12 } } },
  { n = 3, x = 30, y = 40, place = "Three" },
  { n = 4, x = 50, y = 50, place = "Four", path = { { 30, 40, 120, 50 } } },
  { n = 5, x = 60, y = 60, place = "Five" },
}
local legs = ns.Route.legs(five, 1)
check(#legs == 3 and legs[1][1] == 1 and legs[2][1] == 2 and legs[3][1] == 3, "three legs: green, blue, grey")
check(#legs[1][2] == 1 and #legs[2][2] == 3 and #legs[3][2] == 1, "the first leg's path, two walked bits and a flight, one straight line")
check(legs[2][2][1][3] == 20 and legs[2][2][1][4] == 15 and legs[2][2][3][1] == 12, "path points in order")
check(legs[3][2][1][1] == 30 and legs[3][2][1][2] == 10 and legs[3][2][1][4] == 40, "no path: straight from the stop before")
legs = ns.Route.legs(five, 4)
check(#legs == 2 and legs[1][1] == 1 and legs[1][2][1][3] == 100, "the next three: stop 4 is green now, a point off the map sits on its edge")
check(#ns.Route.legs({ { n = 1, x = 1, y = 1 } }, 1)[1][2] == 0, "no line to a first stop without a path")
-- The same road both ways: the way on from stop 1 goes back down the road taken to it. On a 1000 x 1000 canvas,
-- 0.3 (3 px) apart counts as the same road; the rest of the leg (off to the east) is its own.
do
  local both = { { 1, { { 50, 80, 50, 50 }, { 50, 50, 50, 20 } } },            -- up the road to stop 1
                 { 2, { { 50.3, 20, 50.3, 50 }, { 50.3, 50, 80, 50 } } } }     -- back down it, then east
  local sh = ns.Route.shared(both, 1000, 1000)
  check(sh[2] and sh[2][1] and not sh[2][2] and not sh[1], "the way back along the same road is shared, the turn east isn't")
  local d = ns.Route.dashes({ 50, 20, 50, 50 }, 1000, 1000)   -- 300 px: dashes of 8 with gaps of 8
  check(#d == 19 and d[1][2] == 200 and d[1][4] == 208 and d[2][2] == 216, "a shared stretch is cut into dashes: " .. #d)
  local far = { { 1, { { 10, 10, 10, 90 } } }, { 2, { { 90, 10, 90, 90 } } } }
  check(next(ns.Route.shared(far, 1000, 1000)) == nil, "roads apart aren't shared")
end

-- The arrow and the stops drawn move on as you get there.
Crewlog_Inbox.routes = { [me] = { map = 1411, zone = "Durotar", stops = five } }
ns.UI.RouteItem().children[2].run()
local function window() local out = {} for _, w in ipairs(ns.Route.window()) do out[#out + 1] = w.index .. ":" .. w.slot end return table.concat(out, " ") end
check(window() == "1:1 2:2 3:3" and select(2, ns.Route.target()) == 1, "starts with stops 1-3, the arrow on 1")
check(H.chat[#H.chat]:find("three at a time, with an arrow", 1, true), "says how it works")
local function routeMenu(text) for _, c in ipairs(ns.UI.RouteItem().children) do if c.text == text then return c end end end
local menu = ns.UI.RouteItem().children
check(menu[1].title == "Show" and menu[#menu - 5].divider and menu[#menu - 4].title == "Options"
  and menu[#menu - 3].text == "Arrow to the next stop" and menu[#menu - 3].isOn() and not menu[#menu - 3].radio
  and menu[#menu - 2].divider and menu[#menu - 1].text == "Sort quest tracker by route" and not menu[#menu - 1].isOn
  and menu[#menu].text == "Clear route", "menu: the routes, then the options, then sort (an action) and clear")
check(ns.Route.stepText() == "1 of 5" and ns.Route.barState().title == "Just me" and ns.Route.barState().step == "1 of 5",
  "the arrow and the map's bar say where you are")
st.pos = { 0.70, 0.70 }
check(ns.Arrow.tick() == "far" and select(2, ns.Route.target()) == 1, "far away: the arrow keeps pointing to 1")
st.pos = { 0.102, 0.101 }
check(ns.Arrow.tick() == "here" and select(2, ns.Route.target()) == 2 and window() == "2:1 3:2 4:3", "at stop 1: the arrow and the stops drawn move on to 2")
ns.Route.reached()   -- ">": on to 3
check(window() == "3:1 4:2 5:3" and select(2, ns.Route.target()) == 3, "\">\": 3 is the green one now")
st.pos = { 0.30, 0.40 }
check(ns.Arrow.tick() == "here" and window() == "4:1 5:2" and select(2, ns.Route.target()) == 4, "at 3: on to 4 and 5")
check(ns.Route.stepText() == "4 of 5", "4 of 5")
st.pos = nil
check(ns.Arrow.tick() == "off", "out of the zone: just where to go")
ns.Route.reached(); ns.Route.reached()
check(ns.Route.target() == nil and window() == "" and H.chat[#H.chat]:find("last stop", 1, true), "the route done")
check(ns.Route.barState().step == "done", "the bar says done")
ns.Route.back()
check(window() == "5:1" and select(2, ns.Route.target()) == 5, "\"<\" after the end: back to the last stop")
ns.Route.back(); ns.Route.back()
check(window() == "3:1 4:2 5:3" and select(2, ns.Route.target()) == 3, "\"<\" steps back, the stops drawn with it")
ns.Route.back(); ns.Route.back(); ns.Route.back()
check(select(2, ns.Route.target()) == 1, "not before the first stop")
-- With the arrow off, reaching a stop still moves the route on.
routeMenu("Arrow to the next stop").run()
check(not ns.Arrow.on() and H.chat[#H.chat]:find("arrow to the next stop off", 1, true), "the arrow turned off says so")
st.pos = { 0.70, 0.70 }
check(ns.Arrow.follow() == false and select(2, ns.Route.target()) == 1, "arrow off, far away: stays on 1")
st.pos = { 0.102, 0.101 }
check(ns.Arrow.follow() == true and select(2, ns.Route.target()) == 2, "arrow off, at stop 1: the route moves on to 2")
st.pos = nil
routeMenu("Arrow to the next stop").run()
ns.Route.back()

ns.Route.clear()
ns.UI.RouteItem().children[2].run()   -- and pick it again: from the start
check(window() == "1:1 2:2 3:3", "a route picked again starts over")
ns.Route.reached(); ns.Route.reached(); ns.Route.reached(); ns.Route.reached(); ns.Route.reached()
check(ns.Route.stepText() == "done", "past the last stop: done")
Crewlog_Inbox.routes[me].stops = { five[1], five[2], five[3], five[4] }
check(window() == "1:1 2:2 3:3", "a new route from the app (after a sync) starts over")
routeMenu("Arrow to the next stop").run()
check(not ns.Arrow.on() and not routeMenu("Arrow to the next stop").isOn(), "the arrow can be turned off")
routeMenu("Arrow to the next stop").run()
-- The quest tracker in route order (opt-in): the quests of the stops from the arrow's on, then the rest as they were.
local watches = { 900, 793, 791, 792 }
C_QuestLog.GetNumQuestWatches = function() return #watches end
C_QuestLog.GetQuestIDForQuestWatchIndex = function(i) return watches[i] end
C_QuestLog.RemoveQuestWatch = function(id) for i, w in ipairs(watches) do if w == id then table.remove(watches, i) return end end end
C_QuestLog.AddQuestWatch = function(id) watches[#watches + 1] = id end
local stopsQ = { five[1], five[2], five[3], five[4] }
stopsQ[1].quests, stopsQ[2].quests, stopsQ[3].quests = { 791 }, { 792, 791 }, { 794 }
Crewlog_Inbox.routes[me].stops = stopsQ
check(table.concat(watches, " ") == "900 793 791 792", "not sorted until it's picked")
routeMenu("Sort quest tracker by route").run()
check(table.concat(watches, " ") == "791 792 900 793" and H.chat[#H.chat]:find("sorted by the route", 1, true),
  "sorted: the route's quests first, in route order (794 isn't watched: not added), then the rest")
local inLog = function(id) return id == 794 or id == 795 end
local order = ns.Route.trackerOrder({ stops = { { quests = { 791 } }, { quests = { 794 } }, { quests = { 792 } }, { quests = { 795 } } } },
  1, { 900, 791, 792 }, inLog)
check(table.concat(order, " ") == "791 794 792 900", "quests in the log for the next three stops are watched too, those further on aren't")
ns.Route.reached()
check(table.concat(watches, " ") == "791 792 900 793", "the arrow moving on leaves the tracker as it is")
routeMenu("Sort quest tracker by route").run()
check(table.concat(watches, " ") == "792 791 900 793", "sorted again from the arrow's new stop")
check(not ns.Route.sortTracker() and H.chat[#H.chat]:find("already in route order", 1, true), "already in order: says so")
C_QuestLog.AddQuestWatch = function(id) table.insert(watches, 1, id) end   -- as Forever does: new watches on top
watches = { 900, 793, 791, 792 }
ns.Route.back()
routeMenu("Sort quest tracker by route").run()
check(table.concat(watches, " ") == "791 792 900 793", "a client that puts new watches on top still ends up in route order")
five[1].quests, five[2].quests, five[3].quests = nil, nil, nil
routeMenu("Clear route").run()
check(db.ui.route == nil and db.ui.routeFrom == nil, "Clear route forgets where you were")
Crewlog_Inbox.routes = nil

-- Direction: counter-clockwise from north, from the world's coordinates when the game gives them.
local h, a = ns.Arrow.heading(1411, 50, 50, 50, 40)
check(h == nil and math.abs(a) < 1e-9, "north on the map, no yards without world positions")
h, a = ns.Arrow.heading(1411, 50, 50, 40, 50)
check(math.abs(a - math.pi / 2) < 1e-9, "west is a quarter turn left")
CreateVector2D = function(x, y) return { x = x, y = y } end
C_Map.GetWorldPosFromMapPos = function(_, v) return 1, { x = -v.y * 1000, y = -v.x * 1500 } end
h, a = ns.Arrow.heading(1411, 50, 50, 50, 40)
check(math.abs(h - 100) < 1e-6 and math.abs(a) < 1e-9, "yards from world positions: " .. tostring(h))
CreateVector2D, C_Map.GetWorldPosFromMapPos = nil, nil
local function mapWith(mgr) return { GetPinFrameLevelsManager = function() return mgr end } end
check(ns.Route.topLevel(mapWith({ maxLevel = 2400 })) == 2410, "route pins sit just above the map's highest pin layer")
check(ns.Route.topLevel(mapWith({ GetValidFrameLevel = function(_, t) return t == "PIN_FRAME_LEVEL_TOPMOST" and 2300 or 2000 end })) == 2310,
  "... or above the topmost layer when the manager doesn't say its maximum")
check(ns.Route.topLevel(nil) == 2010 and ns.Route.topLevel(mapWith({ maxLevel = 9500 })) == 9000, "a sane level without a manager, never past the cap")

GameTooltip.lines = {}
ns.UI.Tooltip(GameTooltip)
check(table.concat(GameTooltip.lines, "\n"):find("for the menu", 1, true), "tooltip explains the click")

-- /way: coordinates copied on the website set the game's map pin
local Way = ns.Way
local z, x, y, note = Way.parse("Thunder Bluff 45.2, 61.3 Cairne")
check(z == "Thunder Bluff" and x == 45.2 and y == 61.3 and note == "Cairne", "parse: zone, x, y (comma fine), note")
z, x, y = Way.parse("42.9 69.2")
check(z == nil and x == 42.9 and y == 69.2, "parse: no zone means here")
check(Way.parse("Durotar") == nil, "parse: no coordinates")
check(SlashCmdList.CREWLOGWAY ~= nil and SLASH_CREWLOGWAY1 == "/way", "takes /way when no waypoint addon has it")
H.chat = {}
SlashCmdList.CREWLOGWAY("Durotar 42.9 69.2")
check(H.pin and H.pin.map == 1411 and math.abs(H.pin.x - 0.429) < 1e-9 and H.tracked == true, "/way Durotar sets and tracks the pin")
check((H.chat[1] or ""):find("map pin set: Durotar 42.9, 69.2", 1, true), "/way says where")
SlashCmdList.CREWLOG("way thunder bluff 45 61")
check(H.pin.map == 1456, "/cl way works too, zone names in any case")
H.pin = nil
SlashCmdList.CREWLOGWAY("Nowhere Land 10 10")
check(H.pin == nil and (H.chat[#H.chat] or ""):find("unknown zone", 1, true), "unknown zone: no pin, says so")
SlashCmdList.CREWLOGWAY("50 50")
check(H.pin and H.pin.map == st.map, "no zone: the player's map")
SlashCmdList.CREWLOGWAY = nil; SLASH_CREWLOGWAY1 = nil
SLASH_TOMTOM_WAY1 = "/way"
check(Way.Start() == false and SlashCmdList.CREWLOGWAY == nil, "leaves /way to TomTom & co.")
SLASH_TOMTOM_WAY1 = nil

-- The route bar on the world map: shown while the map is open and there's a route to pick.
do
  local loose = { __index = function() return function(self) return self end end }
  local mapShown, hooks = false, {}
  MapCanvasDataProviderMixin = { GetMap = function() return nil end }
  CreateFromMixins = function(...) local t = {} for _, m in ipairs({ ... }) do for k, v in pairs(m) do t[k] = v end end return t end
  WorldMapFrame = setmetatable({ IsShown = function() return mapShown end, AddDataProvider = function() end,
    HookScript = function(_, name, fn) hooks[name] = fn end }, loose)
  ns.Route.Start(CrewlogDB)
  Crewlog_Inbox.routes = { [me] = { map = 1411, zone = "Durotar", stops = five } }
  mapShown = true
  hooks.OnShow()
  local bar = _G.CrewlogRouteBar
  check(bar ~= nil and bar.pick.label.text:find("Pick a route", 1, true), "map open, no route shown: the bar offers to pick one")
  bar.pick.scripts.OnClick(bar.pick)                     -- no game menu here: the first route
  check(ns.Route.selected() == ns.Route.SOLO and bar.step.text == "1 of 5" and bar.pick.label.text:find("Just me", 1, true), "picked from the bar")
  bar.forward.scripts.OnClick()
  check(bar.step.text == "2 of 5", "> on the bar steps on")
  bar.back.scripts.OnClick()
  check(bar.step.text == "1 of 5", "< steps back")
  bar.clear.scripts.OnClick()
  check(ns.Route.selected() == nil and bar.pick.label.text:find("Pick a route", 1, true), "Clear on the bar")
  Crewlog_Inbox.routes = nil
  WorldMapFrame, MapCanvasDataProviderMixin, CreateFromMixins = nil, nil, nil
end

-- The hotbar: off until turned on; Sync now plus three buttons, each chosen from a list and remembered.
do
  local Bar, db = ns.Bar, CrewlogDB
  check(not Bar.on() and Bar.frame() == nil, "hotbar: off, and not built, to start with")
  Bar.setOn(true)
  check(Bar.on() and Bar.frame() ~= nil and db.ui.bar == true, "hotbar: on from its setter")
  check(Bar.slot(1).id == "crew" and Bar.slot(2).id == "next" and Bar.slot(3).id == "nextstop", "hotbar: Crew window, Next up and Next stop to start with")
  check(Bar.action("tips") == nil and Bar.action("arrow") == nil, "hotbar: settings aren't actions (they stay in the compass menu)")
  Bar.setSlot(2, "sort")
  check(Bar.slot(2).id == "sort" and db.ui.barSlots[2] == "sort" and db.ui.barSlots[1] == "crew", "hotbar: a chosen action is remembered")
  Bar.setSlot(3, "no-such-action")
  check(Bar.slot(3).id == "nextstop", "hotbar: an unknown action is ignored")
  local frame = Bar.frame()
  local sorted, sortTracker = 0, ns.Route.sortTracker
  ns.Route.sortTracker = function() sorted = sorted + 1 end
  frame.slots[2].scripts.OnClick(frame.slots[2], "LeftButton")
  ns.Route.sortTracker = sortTracker
  check(sorted == 1, "hotbar: a click runs the button's action (Sort quest tracker by route)")
  Bar.setSlot(3, "invites")
  frame.slots[3].scripts.OnClick(frame.slots[3], "LeftButton")
  check(ns.Invites.on() and Bar.slot(3).isOn(), "hotbar: the invites button turns invites only from people you know on, and shows it")
  frame.slots[3].scripts.OnClick(frame.slots[3], "LeftButton")
  check(not ns.Invites.on(), "hotbar: ... and off again")
  db.ui.barSlots[3] = "tips"
  check(Bar.slot(3).id == "nextstop", "hotbar: a slot saved with an action that's gone falls back to its default")
  frame.slots[1].scripts.OnClick(frame.slots[1], "RightButton")   -- no game menu here: the next action in the list
  check(Bar.slot(1).id == "next", "hotbar: right-click without the game's menu moves on to the next action")
  local reloads = H.reloads
  frame.sync.scripts.OnClick(frame.sync, "LeftButton")
  check(H.reloads == reloads + 1, "hotbar: the first button syncs")
  local items = {}
  for _, it in ipairs(ns.UI.MenuItems()) do items[it.text] = it end
  items["Hotbar"].run()
  check(not Bar.on() and db.ui.bar == nil, "hotbar: the menu turns it off")
  SlashCmdList.CREWLOG("bar")
  check(Bar.on(), "hotbar: /cl bar turns it back on")
end

-- After a sync that sent updates, the Sync buttons pulse until the crew's news is in (it needs one more reload).
do
  local UI, db = ns.UI, CrewlogDB
  db.ui.syncSentAt = nil
  local events = db.events
  db.events, db.harvest.quests = {}, {}
  ns.UI.Sync(true)
  check(db.ui.syncSentAt == nil, "news: a sync with nothing to send doesn't wait for news")
  db.events = { { seq = 1 } }
  ns.UI.Sync(true)
  local sentAt = db.ui.syncSentAt
  check(sentAt ~= nil, "news: a sync that sends updates remembers when")
  Crewlog_Inbox.generatedAt = sentAt - 30
  H.advance(5)
  ns.UI.Sync(true)
  check(db.ui.syncSentAt == sentAt, "news: syncing again while waiting keeps the first time (no endless pulsing)")
  local said = #H.chat
  UI.pulsing = nil
  UI.CheckReturns()
  check(UI.pulsing and #H.chat == said + 1 and H.chat[#H.chat]:find("Sync again in a moment", 1, true), "news: older crew data after the reload: pulse and say so")
  GameTooltip.lines = {}
  UI.Tooltip(GameTooltip)
  check(table.concat(GameTooltip.lines, " "):find("sync again in a moment", 1, true), "news: the compass tooltip says it too")
  Crewlog_Inbox.generatedAt = sentAt + 3
  UI.pulsing = nil
  UI.CheckReturns()
  check(not UI.pulsing and db.ui.syncSentAt == nil, "news: once it's in, no pulse and nothing left waiting")
  db.ui.syncSentAt = sentAt
  Crewlog_Inbox.generatedAt = sentAt - 30
  H.advance(700)
  UI.CheckReturns()
  check(db.ui.syncSentAt == nil, "news: after ten minutes without news it stops asking")
  db.events = events
end

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

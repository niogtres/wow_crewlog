-- Wiring: SavedVariables lifecycle, event dispatch, /cl command.
local ADDON, ns = ...
local U, S, C, UI = ns.U, ns.Store, ns.Collector, ns.UI

local VERSION = (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ADDON, "Version")) or "dev"
local say, onOff = U.say, U.onOff
local KEY = "|cffF2C25B"

local db
local debugEvents = false

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_REGEN_ENABLED")
-- pcall: an event this game build doesn't have (ENCOUNTER_END) is an error to register, and the rest still should be.
for ev in pairs(C.handlers) do pcall(frame.RegisterEvent, frame, ev) end

local function describe(ev)
  if ev.k == "PROGRESS" then return string.format("%s %d · objective %d: %d/%d", ev.k, ev.q, ev.o, ev.h, ev.n) end
  if ev.q then return ev.k .. " " .. ev.q end
  if ev.l then return ev.k .. " " .. ev.l end
  if ev.m then return ev.k .. " map " .. ev.m end
  return ev.k
end

C.listeners[#C.listeners + 1] = function(ev)
  if debugEvents then say("|cff8FA39C#" .. ev.s .. "|r " .. describe(ev)) end
end

-- One line as the game loads: what's running and how to reach it. After a sync's reload it says the sync went
-- through; when news is on its way back, UI.CheckReturns speaks instead.
local function greet()
  local synced = type(db.ui.syncAt) == "number" and U.now() - db.ui.syncAt < 120
  db.ui.syncAt = nil
  if UI.newsOnItsWay() then return end
  local inbox, journals, mates, seen = U.inbox(), 0, 0, {}
  for _, j in ipairs((inbox and inbox.journals) or {}) do
    journals = journals + 1
    for _, t in ipairs(j.toons or {}) do
      if t.guid and not db.chars[t.guid] and not seen[t.guid] then seen[t.guid] = true; mates = mates + 1 end
    end
  end
  local crew = journals == 0 and "no journal yet"
    or string.format("%d journal%s, %d crewmate%s", journals, journals == 1 and "" or "s", mates, mates == 1 and "" or "s")
  local data = inbox and ("crew data " .. U.ago(db.lastInbox)) or "no crew data from the app yet"
  local head = synced and "synced: the Crewlog app picks up your progress now" or ("v" .. VERSION .. " loaded")
  say(head .. " · " .. crew .. " · " .. data .. " · " .. KEY .. "/cl help|r or click the compass")
end

frame:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    db = S.init(CrewlogDB, VERSION)
    CrewlogDB = db
    local inbox = U.inbox()
    local dEv, dH = S.prune(db, inbox)
    db.lastInbox = inbox and inbox.generatedAt or nil
    if dEv > 0 or dH > 0 then db.lastPrune = { t = U.now(), events = dEv, harvest = dH } end
    return
  end
  if event == "PLAYER_LOGIN" then
    if not db then return end
    C.start(db)
    UI.Start(db)
    ns.Crew.Start(db)
    ns.Live.listeners[#ns.Live.listeners + 1] = function() ns.Crew.Refresh(C.guid()) end
    ns.Live.Start(db, C.guid(), UnitName("player"))
    -- Each feature starts on its own: one that breaks (a game change) shows its error and the rest still start.
    local function start(fn, ...)
      local ok, err = pcall(fn, ...)
      if not ok then local handler = geterrorhandler and geterrorhandler(); if handler then handler(err) else say(tostring(err)) end end
    end
    start(ns.Guides.note)
    start(ns.Tooltips.Start, C.guid, db)
    start(ns.Way.Start)
    start(ns.Vendor.Start, db)
    start(ns.Givers.Start, db, C.guid())
    start(ns.Invites.Start, db)
    start(ns.Loot.Start, db)
    start(ns.Focus.Start, db)
    start(ns.Pins.Start, db, C.guid)
    start(ns.Route.Start, db)
    start(ns.Arrow.Start, db)
    start(ns.Bar.Start, db)
    UI.CheckReturns()
    greet()
    return
  end
  if event == "PLAYER_REGEN_ENABLED" then UI.OnCombatEnded() return end
  if not db or not C.guid() then return end
  local h = C.handlers[event]
  if h then h(...) end
end)

-- /cl help: one command per line.
local HELP = {
  { "/cl", "your crew (or right-click the compass)" },
  { "/cl next", "what to pick up next where you are" },
  { "/cl sync", "sync now (reloads your UI for a moment; logging out syncs too)" },
  { "/cl status", "what's on and how fresh your crew data is" },
  { "/way Durotar 42.9 69.2", "a map pin from coordinates copied on the website (/cl way … when a waypoint addon owns /way)" },
  { "/cl colors", "a colour per crewmate in your group" },
  { "/cl markers", "a compass over crewmates' heads" },
  { "/cl relay", "your syncs also upload crewmates' progress" },
  { "/cl junk", "sell grey items as you open a vendor" },
  { "/cl repair", "repair as you open a vendor" },
  { "/cl accept", "accept quests as you talk to a quest giver" },
  { "/cl turnin", "turn in quests (waits for crewmates on the same quest)" },
  { "/cl quiet", "at vendors and quest givers, only tell me when something needs me" },
  { "/cl tips", "your crew on quest tooltips, on or off" },
  { "/cl bar", "the Crewlog hotbar: Sync now and three buttons you choose" },
  { "/cl invites", "group and guild invites only from friends, guild, crew and recent whispers" },
  { "/cl focus", "the quest tracker shows this zone's quests, and none from elsewhere" },
  { "/cl focus why", "which of your quests count for this zone, and why" },
  { "/cl autofocus", "the same, by itself, each time you come into another zone" },
  { "/cl loot", "safer loot rolls: big Greed and Pass buttons, Need only with Shift held" },
  { "/cl pins", "bag pins: Alt-click an item in your bags to keep it in its slot through Clean Up Bags" },
  { "/cl plates", "a reminder in dungeons when enemy nameplates are off (the run log sees kills on them), on or off" },
  { "/cl minimap", "hide or show the minimap button" },
  { "/cl debug", "sync details and an echo of every event" },
}

local function help()
  say("Click the compass for the menu. " .. U.SYNC_HINT .. ". Hold Shift as you open a vendor or talk to a quest giver to do it yourself.")
  for _, h in ipairs(HELP) do say(KEY .. h[1] .. "|r " .. h[2]) end
end

local function status()
  local rec = db.chars[C.guid()]
  local evs, harvest = S.pendingCount(db)
  local nChars = 0
  for _ in pairs(db.chars) do nChars = nChars + 1 end
  say(string.format("v%s · %d toon(s) on this account · this toon: %d quests done",
    VERSION, nChars, rec and #rec.completed or 0))
  say((evs + harvest > 0 and string.format("%d update(s) waiting to sync", evs + harvest) or "everything synced") .. " · " .. U.inboxAge(db.lastInbox))
  local fresh, live = 0, ns.Live.list()
  for _, e in ipairs(live) do if ns.Live.fresh(e.peer) then fresh = fresh + 1 end end
  local relayed = 0
  for _ in pairs(db.relay or {}) do relayed = relayed + 1 end
  say(string.format("group: %s · crewmate colours %s · markers %s · crew upload %s",
    ns.Live.channel() and (fresh .. " with Crewlog, live" .. (#live > fresh and (", " .. (#live - fresh) .. " gone quiet") or "")) or "not in a group",
    onOff(db.ui.colors), onOff(db.ui.markers), ns.Live.relayOn() and ("on (" .. relayed .. " waiting)") or "off"))
  say(string.format("at vendors: sell grey items %s · repair %s · at quest givers: accept %s · turn in %s · quiet %s · crew on quest tooltips %s · hotbar %s · invites only from people you know %s",
    onOff(ns.Vendor.junkOn()), onOff(ns.Vendor.repairOn()), onOff(ns.Givers.acceptOn()), onOff(ns.Givers.turnInOn()), onOff(UI.quietOn()),
    onOff(ns.Tooltips.on()), onOff(ns.Bar.on()), onOff(ns.Invites.on())))
  say(string.format("safer loot rolls %s · quest tracker follows your zone %s · bag pins %s", onOff(ns.Loot.on()), onOff(ns.Focus.autoOn()), onOff(ns.Pins.on())))
  say("this toon's progress " .. (ns.Live.key() and "may be uploaded by crewmates (allowed on the website)" or "is uploaded only by you"))
end

-- The insides, for when syncing or the party doesn't behave: what waits for the app, and the live messages.
local function debug()
  local rec = db.chars[C.guid()]
  local evs, harvest = S.pendingCount(db)
  debugEvents = not debugEvents
  say(string.format("this toon: seq %d · waiting for the app: %d event(s), %d harvested quest(s)", rec and rec.seq or 0, evs, harvest))
  say(ns.Live.statusLine())
  say(C.skillsLine())
  say(ns.Runs.debugLine())
  say(ns.Guides.debugLine())
  say("event echo " .. onOff(debugEvents) .. " (/cl debug again turns it " .. onOff(not debugEvents) .. ")")
end

-- Toggles: command -> what it flips.
local TOGGLES = {
  colors = function() ns.Live.setColors(not db.ui.colors) end,
  markers = function() ns.Live.setMarkers(not db.ui.markers) end,
  relay = function() ns.Live.setRelay(not ns.Live.relayOn()) end,
  junk = function() ns.Vendor.setJunk(not ns.Vendor.junkOn()) end,
  repair = function() ns.Vendor.setRepair(not ns.Vendor.repairOn()) end,
  accept = function() ns.Givers.setAccept(not ns.Givers.acceptOn()) end,
  turnin = function() ns.Givers.setTurnIn(not ns.Givers.turnInOn()) end,
  quiet = function() UI.setQuiet(not UI.quietOn()) end,
  tips = function() ns.Tooltips.setOn(not ns.Tooltips.on()) end,
  bar = function() ns.Bar.setOn(not ns.Bar.on()) end,
  invites = function() ns.Invites.setOn(not ns.Invites.on()) end,
  minimap = function() UI.SetMinimapShown(db.ui.hideMinimap == true) end,
  loot = function() ns.Loot.setOn(not ns.Loot.on()) end,
  focus = function() ns.Focus.run(false) end,
  autofocus = function() ns.Focus.setAuto(not ns.Focus.autoOn()) end,
  pins = function() ns.Pins.setOn(not ns.Pins.on()) end,
  plates = function() ns.Runs.setHint(not ns.Runs.hintOn()) end,
}
TOGGLES.colours = TOGGLES.colors

SLASH_CREWLOG1 = "/cl"
SLASH_CREWLOG2 = "/crewlog"
SlashCmdList.CREWLOG = function(msg)
  local way = (msg or ""):match("^%s*[Ww][Aa][Yy]%s+(.*)$")
  if way then ns.Way.run(way) return end
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if not db then say("not loaded yet") return end
  if msg == "" or msg == "crew" then ns.Crew.Toggle(C.guid(), "crew") return end
  if msg == "next" then ns.Crew.Toggle(C.guid(), "next") return end
  if msg == "sync" then UI.Sync(true) return end
  if msg == "help" or msg == "?" then help() return end
  if msg == "status" then status() return end
  if msg == "debug" then debug() return end
  if msg == "focus why" then ns.Focus.why() return end
  if TOGGLES[msg] then TOGGLES[msg]() return end
  say("Unknown command: " .. msg:gsub("|", "||") .. ". " .. KEY .. "/cl help|r lists them.")
end

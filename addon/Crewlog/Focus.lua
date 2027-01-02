-- Quest zone focus: the quest tracker shows the quests of the zone you're in and nothing else. Once with
-- /cl focus (or the compass menu); opt-in, it does it by itself each time you come into another zone.
-- A quest counts for the zone when the game puts it on the zone's map (C_QuestLog.GetQuestsOnMap), when Crewlog's
-- quest data (the Inbox's questZones, from the app) puts its objectives here (or, with nothing left to do, whoever
-- takes it in), or when the log files it under the zone's header and nothing says its work is elsewhere.
-- (Not the log's isOnMap: that follows the world map's last map, not where you are.)
local _, ns = ...
local U = ns.U
local Focus = {}
ns.Focus = Focus

local say = U.say
local ZONE = 3   -- Enum.UIMapType.Zone

local db

--- The zone you're in: its map id and name (a city or a cave counts as the zone above it, unless it's a zone itself).
function Focus.zone()
  local M = C_Map
  if not (M and M.GetBestMapForUnit and M.GetMapInfo) then return nil end
  local id = M.GetBestMapForUnit("player")
  local info = id and M.GetMapInfo(id)
  local seen = 0
  while info and info.mapType and info.mapType > ZONE and info.parentMapID and info.parentMapID > 0 and seen < 6 do
    local up = M.GetMapInfo(info.parentMapID)
    if not up then break end
    info, seen = up, seen + 1
  end
  if info and info.name then return info.mapID or id, info.name end
  local name = rawget(_G, "GetZoneText") and GetZoneText()
  return id, (name ~= "" and name) or nil
end

--- The quests the game shows on these maps: quest id -> the map. Only a pin on the map asked for counts (the game
--- also hands back quests pinned on other maps, a neighbour's or a city's, each with its own mapID), inside it (0–1).
local function onMaps(...)
  local Q, set = C_QuestLog, {}
  if not (Q and Q.GetQuestsOnMap) then return set end
  for i = 1, select("#", ...) do
    local map = select(i, ...)
    local ok, list = pcall(Q.GetQuestsOnMap, map)
    if map and ok and type(list) == "table" then
      for _, e in ipairs(list) do
        local id = type(e) == "table" and (e.questID or e.questId) or e
        local mine = type(e) ~= "table" or ((e.mapID == nil or e.mapID == map)
          and (e.x == nil or (e.x >= 0 and e.x <= 1)) and (e.y == nil or (e.y >= 0 and e.y <= 1)))
        if type(id) == "number" and mine then set[id] = map end
      end
    end
  end
  return set
end

--- Work left on a quest: an objective not done yet (and it isn't ready to hand in).
local function workLeft(id)
  local Q = C_QuestLog
  if Q.ReadyForTurnIn and Q.ReadyForTurnIn(id) then return false end
  local objs = Q.GetQuestObjectives and Q.GetQuestObjectives(id)
  if type(objs) ~= "table" then return false end
  for _, o in ipairs(objs) do if type(o) == "table" and not o.finished then return true end end
  return false
end

local function mapName(m)
  local info = m and C_Map and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return info and info.name or ("map " .. tostring(m))
end

local function has(list, v)
  for _, x in ipairs(type(list) == "table" and list or {}) do if x == v then return true end end
  return false
end

local function names(list)
  local out = {}
  for _, m in ipairs(list) do out[#out + 1] = mapName(m) end
  return table.concat(out, " and ")
end

--- The quests in your log: { id, title, inZone, why, skip } in log order, for the zone called zoneName (its map, and
--- the map you're on). The log files a quest under its quest giver's zone (Deepmoss Spider Eggs under the Barrens:
--- Mebok is in Ratchet, the eggs in Stonetalon), and the game doesn't pin every quest on the map: so a quest counts
--- when the game pins it here, or when Crewlog's quest data puts its work here (or, with nothing left to do, its
--- turn-in); under the zone's heading it counts unless the data or the game says its work is elsewhere.
function Focus.questsFor(zoneName, ...)
  local Q, out, header = C_QuestLog, {}, nil
  local zoneMap = (...)
  local mapped = onMaps(...)
  local canMap = Q.GetQuestsOnMap ~= nil and select("#", ...) > 0
  local inbox = U.inbox()
  local data = inbox and type(inbox.questZones) == "table" and inbox.questZones or {}
  local n = Q.GetNumQuestLogEntries() or 0
  for i = 1, n do
    local info = Q.GetInfo(i)
    if info and info.isHeader then
      header = info.title
    elseif info and info.questID and info.questID > 0 and not info.isHidden then
      local id, why, skip = info.questID, nil, nil
      local left, qz = workLeft(id), data[info.questID]
      -- What Crewlog's data knows: where the work is while there is some, else where it's taken in.
      local where = qz and ((left and #(qz.work or {}) > 0 and qz.work) or (not left and qz.turnIn and { qz.turnIn })) or nil
      local underHere = zoneName ~= nil and header == zoneName
      if mapped[id] then
        why = "on map " .. mapped[id]
      elseif where and zoneMap and has(where, zoneMap) then
        why = left and "its objectives are here" or "you hand it in here"
      elseif underHere and where then
        skip = string.format("listed under %s, but %s %s", header, left and "its objectives are in" or "you hand it in in", names(where))
      elseif underHere then
        if canMap and left then skip = "under " .. header .. " in the log, but its work isn't on this map"
        else why = "under " .. header .. " in the log" end
      end
      out[#out + 1] = { id = id, title = info.title, inZone = why ~= nil, why = why, skip = skip }
    end
  end
  return out
end

local function here()
  local zoneMap, zoneName = Focus.zone()
  local best = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  return zoneName, Focus.questsFor(zoneName, zoneMap, best ~= zoneMap and best or nil), zoneMap, best
end

--- /cl focus why: which quests count for this zone, and why.
function Focus.why()
  local zoneName, quests, zoneMap, best = here()
  say(string.format("zone %s (map %s%s):", zoneName or "?", tostring(zoneMap), best ~= zoneMap and (", you're on map " .. tostring(best)) or ""))
  local any = false
  for _, q in ipairs(quests) do
    if q.inZone then any = true; say("  " .. (q.title or q.id) .. ": " .. q.why) end
  end
  for _, q in ipairs(quests) do
    if q.skip then say("  not " .. (q.title or q.id) .. ": " .. q.skip) end
  end
  if not any then say("  none of your quests.") end
end

local function watchedSet()
  local Q, set = C_QuestLog, {}
  for i = 1, Q.GetNumQuestWatches() or 0 do
    local id = Q.GetQuestIDForQuestWatchIndex(i)
    if id then set[id] = true end
  end
  return set
end

--- Tracks this zone's quests and untracks the rest. quiet: only speak when something changed (the automatic run).
--- Returns how many it now tracks, or nil when it changed nothing.
function Focus.run(quiet)
  local Q = C_QuestLog
  if not (Q and Q.GetNumQuestWatches and Q.GetQuestIDForQuestWatchIndex and Q.AddQuestWatch and Q.RemoveQuestWatch) then
    if not quiet then say("this game client can't change the quest tracker.") end
    return nil
  end
  if InCombatLockdown and InCombatLockdown() then
    if not quiet then say("can't change the quest tracker in combat: try again after the fight.") end
    return nil
  end
  local zoneName, quests = here()
  local here = 0
  for _, q in ipairs(quests) do if q.inZone then here = here + 1 end end
  if here == 0 then
    if not quiet then say("none of your quests are in " .. (zoneName or "this zone") .. ": the quest tracker stays as it was.") end
    return nil
  end
  local watched, added, removed, skipped = watchedSet(), {}, {}, {}
  for _, q in ipairs(quests) do
    if q.inZone and not watched[q.id] then Q.AddQuestWatch(q.id); added[#added + 1] = q.title or q.id
    elseif not q.inZone and watched[q.id] then Q.RemoveQuestWatch(q.id); removed[#removed + 1] = q
    end
    if q.skip then skipped[#skipped + 1] = q end
  end
  if #added + #removed == 0 then
    if not quiet then say(string.format("the quest tracker already shows just %s's %d quest%s.", zoneName or "this zone", here, here == 1 and "" or "s")) end
    return here
  end
  if not (quiet and db and db.ui.quiet) then
    -- Quests the log files under this zone but whose work is elsewhere: said first, so the summary comes last.
    if #skipped > 0 then
      local parts = {}
      for _, q in ipairs(skipped) do parts[#parts + 1] = (q.title or q.id) .. " (" .. q.skip .. ")" end
      say("not tracked: " .. table.concat(parts, "; ") .. ".")
    end
    local gone = {}
    for _, q in ipairs(removed) do if not q.skip then gone[#gone + 1] = q.title or q.id end end
    say(string.format("tracking %d quest%s in %s%s%s%s.", here, here == 1 and "" or "s", zoneName or "this zone",
      #removed > 0 and string.format(" (%d elsewhere untracked)", #removed) or "",
      #added > 0 and (": added " .. table.concat(added, ", ")) or "",
      #gone > 0 and ("; untracked " .. table.concat(gone, ", ")) or ""))
  end
  return here
end

function Focus.autoOn() return db ~= nil and db.ui.focusZone == true end

function Focus.setAuto(on)
  db.ui.focusZone = on or nil
  say(on and "the quest tracker follows you: each zone you come into, it shows that zone's quests (and none from elsewhere)."
    or "the quest tracker no longer changes as you change zones.")
  if on then Focus.run(true) end
end

local pending
local function later()
  if pending or not Focus.autoOn() then return end
  pending = true
  -- The quest log's map flags catch up a moment after the zone changes.
  local after = C_Timer and C_Timer.After
  -- A second look a little later: the game pins some quests on the new map only after a few seconds.
  local function again() if Focus.autoOn() and not (InCombatLockdown and InCombatLockdown()) then Focus.run(true) end end
  local function go() pending = nil; if Focus.autoOn() then Focus.run(true); if after then after(6, again) end end end
  if after then after(2, go) else go() end
end

local handlers = {
  ZONE_CHANGED_NEW_AREA = later,
  PLAYER_REGEN_ENABLED = function() if Focus.autoOn() and Focus.owed then Focus.owed = nil; later() end end,
}

function Focus.Start(database)
  db = database
  local f = CreateFrame("Frame")
  for ev in pairs(handlers) do f:RegisterEvent(ev) end
  f:SetScript("OnEvent", function(_, ev, ...)
    if ev == "ZONE_CHANGED_NEW_AREA" and InCombatLockdown and InCombatLockdown() then Focus.owed = true return end
    handlers[ev](...)
  end)
end

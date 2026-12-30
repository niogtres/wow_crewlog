-- Turns quest events into the per-character snapshot + append-only event log (DESIGN §5.1–5.3).
-- Event kinds: ACCEPT, TURNIN, ABANDON, PROGRESS, LEVEL, ZONE; INST_IN, INST_OUT, PULL, BOSS (dungeon and raid runs; the
-- rest of a run's report, Runs.lua).
local _, ns = ...
local U, S, H = ns.U, ns.Store, ns.Harvest
local C = {}
ns.Collector = C

C.REMOVE_CHECK_DELAY = 0.3 -- seconds to let QUEST_TURNED_IN / completion flags settle before calling it an abandon
C.LOG_DEBOUNCE = 0.5

local db, guid
local recentTurnIn = {} -- [questID] = time, to tell turn-ins from abandons on QUEST_REMOVED
C.listeners = {}        -- functions(ev) called after each recorded event (debug printing)

local function emit(ev)
  ev = S.append(db, guid, ev)
  for _, fn in ipairs(C.listeners) do fn(ev) end
  return ev
end

-- One quest as stored in rec.log: { title, lvl, o = { { h = have, n = need, f = finished }, ... } }
local function readQuest(qid)
  local idx = C_QuestLog.GetLogIndexForQuestID(qid)
  local info = idx and C_QuestLog.GetInfo(idx)
  local q = { title = info and info.title, lvl = info and info.level, o = {} }
  local objs = C_QuestLog.GetQuestObjectives(qid)
  if type(objs) == "table" then
    for i, o in ipairs(objs) do
      q.o[i] = { h = o.numFulfilled or 0, n = o.numRequired or 0, f = o.finished and true or false, t = U.objectiveLabel(o.text) }
    end
  end
  return q
end

-- Whole log, skipping zone headers (isHeader rows have questID 0).
local function readLog()
  local log = {}
  local n = C_QuestLog.GetNumQuestLogEntries() or 0
  for i = 1, n do
    local info = C_QuestLog.GetInfo(i)
    if info and not info.isHeader and info.questID and info.questID > 0 then
      log[info.questID] = readQuest(info.questID)
    end
  end
  return log
end

-- Compare stored vs fresh objectives of one quest; emit PROGRESS per changed objective.
local function diffQuest(qid, old, new)
  if not old then return end
  for i, o in ipairs(new.o) do
    local prev = old.o[i]
    if prev and (prev.h ~= o.h or prev.f ~= o.f) and o.h >= prev.h then
      emit({ k = "PROGRESS", q = qid, o = i, h = o.h, n = o.n, f = o.f or nil })
    end
  end
end

local function refreshQuest(qid)
  local rec = S.char(db, guid)
  local old = rec.log[qid]
  if not old then return end
  local new = readQuest(qid)
  diffQuest(qid, old, new)
  rec.log[qid] = new
end

local function refreshLog()
  local rec = S.char(db, guid)
  local fresh = readLog()
  for qid, new in pairs(fresh) do diffQuest(qid, rec.log[qid], new) end
  -- Quests that appeared without QUEST_ACCEPTED (shared/auto quests) or vanished silently are just synced;
  -- accepts and removals proper come from their own events.
  rec.log = fresh
end

-- Where the toon stands, for the website's route map: zone map id plus 0-100 coordinates, the same scale as quest
-- data. Taken every POS_EVERY seconds and on zone changes, because when the game saves (PLAYER_LEAVING_WORLD) it
-- often can't say any more. Inside an instance there is no position, and none is kept: an old one would be wrong.
C.POS_EVERY = 20
local function notePos()
  local rec = guid and S.char(db, guid)
  if not rec then return end
  if IsInInstance and IsInInstance() then rec.pos = nil return end
  local map = C_Map.GetBestMapForUnit("player")
  local pos = map and C_Map.GetPlayerMapPosition(map, "player")
  local x, y
  if pos and pos.GetXY then x, y = pos:GetXY() end
  if x and y and (x > 0 or y > 0) then
    rec.pos = { map = map, x = math.floor(x * 1000 + 0.5) / 10, y = math.floor(y * 1000 + 0.5) / 10 }
  end
end
C.notePos = notePos

-- Dungeon and raid runs (0.9.39+): when the toon goes in and comes out, and the bosses killed, for how long a run
-- takes. INST_IN / INST_OUT: m = the instance's map id, h = group size, n = its max players, l = level. BOSS: m = the
-- instance, o = encounter id, f = killed (not a wipe), h = group size. The instance the toon is in is kept (rec.inst),
-- so a reload or logging back in inside goes on with the same run; logged out inside and back in outside, the run
-- ended when the toon was last seen.
local function groupSize() return GetNumGroupMembers and GetNumGroupMembers() or 0 end
local function currentInstance()
  if not (IsInInstance and GetInstanceInfo) then return nil end
  local inside, kind = IsInInstance()
  if not inside or (kind ~= "party" and kind ~= "raid") then return nil end
  local _, _, _, _, maxPlayers, _, _, id = GetInstanceInfo()
  return id, maxPlayers
end
-- 0.9.40+: d = "money~xp" (copper and xp into the level) on the way in and out, for what a run brought in; left out
-- for an out at a later login (lastSeen), when the money then isn't the money at the way out.
local function purse()
  local money = GetMoney and GetMoney() or nil
  local xp = UnitXP and UnitXP("player") or nil
  if not money and not xp then return nil end
  return tostring(money or "") .. "~" .. tostring(xp or "")
end
local function noteInstance(outAt)
  local rec = guid and S.char(db, guid)
  if not rec then return end
  local id, maxPlayers = currentInstance()
  if id == rec.inst then return end
  if rec.inst then emit({ k = "INST_OUT", m = rec.inst, h = groupSize(), t = outAt, d = not outAt and purse() or nil }) end
  rec.inst = id
  if id then
    emit({ k = "INST_IN", m = id, n = maxPlayers, h = groupSize(), l = rec.level, d = purse() })
    if C.onInstance then C.onInstance(id) end
  end
end
C.noteInstance = noteInstance

local function completedList()
  local ids = C_QuestLog.GetAllCompletedQuestIDs() or {}
  return U.copySorted(ids)
end

-- Professions (addon 0.9.30+): skill line id -> { r = rank, m = max }, for the website's profession quests. The ids
-- are QuestieDB's requiredSkill ones. Nil when the game offers neither API (the website then shows none); an empty
-- table when the toon has no profession.
C.SKILL_IDS = {
  Alchemy = 171, Blacksmithing = 164, Enchanting = 333, Engineering = 202, Herbalism = 182, Leatherworking = 165,
  Mining = 186, Skinning = 393, Tailoring = 197, Cooking = 185, ["First Aid"] = 129, Fishing = 356,
}
local function readSkills()
  local out, asked = {}, false
  if GetProfessions and GetProfessionInfo then
    asked = true
    local ixs = { GetProfessions() }
    for i = 1, 6 do
      local ix = ixs[i]
      if ix then
        local name, _, rank, max, _, _, line = GetProfessionInfo(ix)
        local id = (type(line) == "number" and line > 0 and line) or C.SKILL_IDS[name]
        if id and rank then out[id] = { r = rank, m = max } end
      end
    end
  end
  if not next(out) and GetNumSkillLines and GetSkillLineInfo then
    asked = true
    for i = 1, GetNumSkillLines() or 0 do
      local name, header, _, rank, _, _, max = GetSkillLineInfo(i)
      local id = not header and C.SKILL_IDS[name]
      if id and rank then out[id] = { r = rank, m = max } end
    end
  end
  return asked and out or nil
end
-- At login and at a /reload the game often hasn't loaded the skill lines yet and answers "none": only
-- SKILL_LINES_CHANGED (sent once they're in, and on every change) may save an empty list over a known one.
local function noteSkills(rec, trustEmpty)
  local ok, skills = pcall(readSkills)
  if ok and skills and (next(skills) or trustEmpty) then rec.skills = skills end
end
-- For /cl debug: what the game answers right now.
function C.skillsLine()
  local ok, skills = pcall(readSkills)
  if not ok then return "professions: the game's API failed (" .. tostring(skills) .. ")" end
  if not skills then return "professions: the game offers no profession API" end
  local names, parts = {}, {}
  for n, id in pairs(C.SKILL_IDS) do names[id] = n end
  for id, s in pairs(skills) do parts[#parts + 1] = (names[id] or ("skill " .. id)) .. " " .. tostring(s.r) .. "/" .. tostring(s.m) end
  table.sort(parts)
  local nProf = GetProfessions and select("#", GetProfessions()) or -1
  return "professions: " .. (#parts > 0 and table.concat(parts, ", ") or "none read") ..
    string.format(" · GetProfessions %s · skill lines %s", nProf >= 0 and (nProf .. " value(s)") or "missing",
      GetNumSkillLines and tostring(GetNumSkillLines()) or "missing")
end
C.readSkills = readSkills

-- PLAYER_LOGIN: refresh the full snapshot for the current character.
function C.start(theDb)
  db = theDb
  guid = UnitGUID("player")
  local rec = S.char(db, guid)
  local _, class, classId = UnitClass("player")
  local _, race, raceId = UnitRace("player")
  rec.name = UnitName("player")
  rec.realmId = U.realmIdFromPlayerGuid(guid)
  rec.class, rec.race = class, race
  -- numeric ids match QuestieDB's requiredRaces/requiredClasses masks (Skyborne = 95/96)
  rec.classId, rec.raceId = classId, raceId
  rec.sex = UnitSex and UnitSex("player") or nil   -- 2 male, 3 female: picks the toon's portrait on the website
  rec.faction = UnitFactionGroup("player")
  rec.level = UnitLevel("player")
  rec.map = C_Map.GetBestMapForUnit("player")
  rec.completed = completedList()
  rec.completedHash = U.hashIds(rec.completed)
  rec.log = readLog()
  local lastSeen = rec.lastSeen
  rec.lastSeen = U.now()
  noteSkills(rec)
  H.reset()
  notePos()
  noteInstance(lastSeen)
  if C_Timer.NewTicker and not C.posTicker then C.posTicker = C_Timer.NewTicker(C.POS_EVERY, notePos) end
  return rec
end

function C.guid() return guid end
C.emit = function(ev) return emit(ev) end
function C.db() return db end
--- The dungeon or raid the toon is in (its map id), or nil.
function C.inst() local rec = guid and db and S.char(db, guid) return rec and rec.inst end

C.handlers = {
  QUEST_ACCEPTED = function(qid)
    local rec = S.char(db, guid)
    if rec.log[qid] then return end
    rec.log[qid] = readQuest(qid)
    emit({ k = "ACCEPT", q = qid })
    H.onAccepted(db, qid)
  end,

  QUEST_TURNED_IN = function(qid, xp)
    local rec = S.char(db, guid)
    recentTurnIn[qid] = U.now()
    rec.log[qid] = nil
    if U.sortedInsert(rec.completed, qid) then rec.completedHash = U.hashIds(rec.completed) end
    emit({ k = "TURNIN", q = qid, x = (xp and xp > 0) and xp or nil })
  end,

  QUEST_REMOVED = function(qid)
    if recentTurnIn[qid] then recentTurnIn[qid] = nil return end
    C_Timer.After(C.REMOVE_CHECK_DELAY, function()
      if recentTurnIn[qid] then recentTurnIn[qid] = nil return end
      local rec = S.char(db, guid)
      if not rec.log[qid] then return end -- already handled
      rec.log[qid] = nil
      if C_QuestLog.IsQuestFlaggedCompleted(qid) then
        -- turned in without QUEST_TURNED_IN reaching us
        if U.sortedInsert(rec.completed, qid) then rec.completedHash = U.hashIds(rec.completed) end
        emit({ k = "TURNIN", q = qid })
      else
        emit({ k = "ABANDON", q = qid })
      end
    end)
  end,

  QUEST_WATCH_UPDATE = function(qid)
    -- objectives settle on the next frame
    C_Timer.After(0, function() refreshQuest(qid) end)
  end,

  QUEST_LOG_UPDATE = function()
    U.debounce("log", C.LOG_DEBOUNCE, refreshLog)
  end,

  PLAYER_LEVEL_UP = function(level)
    local rec = S.char(db, guid)
    rec.level = level
    emit({ k = "LEVEL", l = level })
  end,

  ZONE_CHANGED_NEW_AREA = function()
    local rec = S.char(db, guid)
    local map = C_Map.GetBestMapForUnit("player")
    if not map or map == rec.map then return end
    -- At PLAYER_LOGIN the map is often not known yet; the first fix is a position, not a zone change.
    local known = rec.map ~= nil
    rec.map = map
    notePos()
    if known then emit({ k = "ZONE", m = map }) end
  end,

  -- Every loading screen: into or out of a dungeon or raid.
  PLAYER_ENTERING_WORLD = function() noteInstance() end,

  -- d = the boss's name (0.9.40+). PULL: the fight began, for how long each took.
  ENCOUNTER_START = function(encounterId, name, _, size)
    emit({ k = "PULL", m = currentInstance(), o = encounterId, h = size or groupSize(), d = name })
  end,
  ENCOUNTER_END = function(encounterId, name, _, size, success)
    local id = currentInstance()
    emit({ k = "BOSS", m = id, o = encounterId, f = success == 1 or success == true, h = size or groupSize(), d = name })
  end,

  QUEST_DETAIL = function(startItemID) H.onDetail(db, startItemID) end,
  GOSSIP_SHOW = function() H.onGossip(db) end,
  QUEST_GREETING = function() H.onGreeting(db) end,
  QUEST_COMPLETE = function() H.onComplete(db) end,

  PLAYER_LOGOUT = function()
    local rec = S.char(db, guid)
    rec.lastSeen = U.now()
  end,

  -- One last look when the game saves (a /reload, which is what Sync does, or logging out); if the game can't
  -- say by then, the last position taken stays.
  PLAYER_LEAVING_WORLD = function()
    notePos()
    local rec = guid and S.char(db, guid)
    if rec then noteSkills(rec) end
  end,
}
C.handlers.SKILL_LINES_CHANGED = function()
  local rec = guid and S.char(db, guid)
  if rec then noteSkills(rec, true) end
end
C.handlers.UNIT_QUEST_LOG_CHANGED = function(unit) if unit == "player" then C.handlers.QUEST_LOG_UPDATE() end end

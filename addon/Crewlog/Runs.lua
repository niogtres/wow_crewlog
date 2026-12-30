-- Instance run reports (0.9.40+): who was in the group, what died, who of the group died, what dropped to whom and
-- who rolled what, while the toon is in a dungeon or raid (INST_IN .. INST_OUT, Collector.lua). Every crewmate's addon
-- logs the same run; the website puts their logs together. Nothing of this shows in game.
--
-- Event kinds, all with m = the instance's map id and d = the details (fields joined by "~", list entries by ";"):
--   GROUP   h = group size; d = "guid~name~CLASS~level;...", the whole group: on the way in and when it changes inside
--   KILL    o = npc id; d = "uid~name": uid = the creature's zone and spawn uid, the same one in every crewmate's log
--   DEATH   d = "guid~name": someone of the group died (a wipe is the whole group dead)
--   LOOT    o = item id, h = count; d = "guid~name~item name~quality"
--   ROLL    o = item id; d = "what~guid~name~roll": what = start, need, greed, de, pass, won, allpass, or the
--           rolled need, greed or de ("rneed" etc. with the number); /roll is d = "random~guid~name~roll~low~high"
--   LOOTMSG d = a loot line we can't read (another wording than the game's own strings), kept to learn from
local _, ns = ...
local U, C = ns.U, ns.Collector
local R = {}
ns.Runs = R

R.GROUP_DEBOUNCE = 2
R.MAX_LINE = 240

local function emit(ev)
  ev.m = ev.m or C.inst()
  return C.emit(ev)
end

local function clean(v)
  if v == nil then return "" end
  return (tostring(v):gsub("[~;]", " "))
end
local function join(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[i] = clean((select(i, ...))) end
  return table.concat(parts, "~")
end
local function bare(name) return name and (name:gsub("%-.*$", "")) or name end

-- The group as unit tokens: the player, then party1..4 or raid1..40 (which includes the player).
local function units()
  local out = { "player" }
  if IsInRaid and IsInRaid() then
    for i = 1, 40 do out[#out + 1] = "raid" .. i end
  else
    for i = 1, 4 do out[#out + 1] = "party" .. i end
  end
  return out
end

local byName, byGuid = {}, {}   -- the group now: bare name -> guid, guid -> unit token
local lastGroup                 -- the group's guids as last logged

local function readGroup()
  local list, seen = {}, {}
  byName, byGuid = {}, {}
  for _, u in ipairs(units()) do
    local g = UnitGUID(u)
    if g and not seen[g] then
      seen[g] = true
      local name = UnitName(u)
      local _, class = UnitClass(u)
      byName[bare(name) or ""] = g
      byGuid[g] = u
      list[#list + 1] = { g = g, line = join(g, name, class, UnitLevel and UnitLevel(u) or "") }
    end
  end
  table.sort(list, function(a, b) return a.g < b.g end)
  return list
end

function R.noteGroup(force)
  if not C.inst() then return end
  local list = readGroup()
  local guids, lines = {}, {}
  for i, e in ipairs(list) do guids[i] = e.g; lines[i] = e.line end
  local key = table.concat(guids, ",")
  if not force and key == lastGroup then return end
  lastGroup = key
  emit({ k = "GROUP", h = #list, d = table.concat(lines, ";") })
end

-- On the way into an instance the group is logged (C.onInstance, below). After a /reload inside it isn't known yet:
-- the first thing that needs it reads (and logs) it.
local function knowGroup() if not lastGroup then R.noteGroup() end end

-- The guid of a name in a loot line: "You" lines are the player, others are looked up in the group.
local function whoIs(name)
  if not name then return nil end
  return byName[bare(name)]
end

-- Item link -> id, name, quality (from the link's colour when the item isn't cached).
local QUALITY = { ["9d9d9d"] = 0, ffffff = 1, ["1eff00"] = 2, ["0070dd"] = 3, a335ee = 4, ff8000 = 5, e6cc80 = 6 }
local function item(link)
  if type(link) ~= "string" then return nil end
  local id = tonumber(link:match("|Hitem:(%d+)"))
  if not id then return nil end
  local name = link:match("|h%[(.-)%]|h")
  local q = QUALITY[(link:match("|c%x%x(%x%x%x%x%x%x)") or ""):lower()]
  if q == nil and GetItemInfo then q = select(3, GetItemInfo(link)) end
  return id, name, q
end

--- The game's format string as a Lua pattern, and which capture is which argument ("%2$s" puts them out of order).
function R.compile(fmt)
  if type(fmt) ~= "string" or fmt == "" then return nil end
  local order, n = {}, 0
  local s = fmt:gsub("%%(%d)%$([sd])", function(pos, t) n = n + 1; order[n] = tonumber(pos); return "\1" .. t end)
  s = s:gsub("%%([sd])", function(t) n = n + 1; order[n] = n; return "\1" .. t end)
  s = s:gsub("[%^%$%(%)%.%[%]%*%+%-%?%%]", "%%%0")
  s = s:gsub("\1s", "(.-)")
  s = s:gsub("\1d", "(%%d+)")
  return "^" .. s .. "$", order
end

local function args(text, pat, order)
  local caps = { text:match(pat) }
  if #caps == 0 then return nil end
  local out = {}
  for i, v in ipairs(caps) do out[order[i] or i] = v end
  return out
end

-- The loot lines we read, by the game's own strings: name = the global, what, and where who, item, count and roll
-- are among the arguments (self = the player). The "x%d" ones come first: the plain line would also match them.
R.LINES = {
  { "LOOT_ITEM_SELF_MULTIPLE", "loot", self = true, item = 1, count = 2 },
  { "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "loot", self = true, item = 1, count = 2 },
  { "LOOT_ITEM_MULTIPLE", "loot", who = 1, item = 2, count = 3 },
  { "LOOT_ITEM_PUSHED_MULTIPLE", "loot", who = 1, item = 2, count = 3 },
  { "LOOT_ITEM_SELF", "loot", self = true, item = 1 },
  { "LOOT_ITEM_PUSHED_SELF", "loot", self = true, item = 1 },
  { "LOOT_ITEM", "loot", who = 1, item = 2 },
  { "LOOT_ITEM_PUSHED", "loot", who = 1, item = 2 },
  { "LOOT_ROLL_ROLLED_NEED", "rneed", roll = 1, item = 2, who = 3 },
  { "LOOT_ROLL_ROLLED_GREED", "rgreed", roll = 1, item = 2, who = 3 },
  { "LOOT_ROLL_ROLLED_DE", "rde", roll = 1, item = 2, who = 3 },
  { "LOOT_ROLL_NEED_SELF", "need", self = true, item = 1 },
  { "LOOT_ROLL_GREED_SELF", "greed", self = true, item = 1 },
  { "LOOT_ROLL_DISENCHANT_SELF", "de", self = true, item = 1 },
  { "LOOT_ROLL_PASSED_SELF", "pass", self = true, item = 1 },
  { "LOOT_ROLL_PASSED_SELF_AUTO", "pass", self = true, item = 1 },
  { "LOOT_ROLL_NEED", "need", who = 1, item = 2 },
  { "LOOT_ROLL_GREED", "greed", who = 1, item = 2 },
  { "LOOT_ROLL_DISENCHANT", "de", who = 1, item = 2 },
  { "LOOT_ROLL_PASSED", "pass", who = 1, item = 2 },
  { "LOOT_ROLL_PASSED_AUTO", "pass", who = 1, item = 2 },
  { "LOOT_ROLL_PASSED_AUTO_FEMALE", "pass", who = 1, item = 2 },
  { "LOOT_ROLL_YOU_WON", "won", self = true, item = 1 },
  { "LOOT_ROLL_WON", "won", who = 1, item = 2 },
  { "LOOT_ROLL_ALL_PASSED", "allpass", item = 1 },
}

local compiled
local function lines()
  if compiled and #compiled > 0 then return compiled end
  compiled = {}
  for _, l in ipairs(R.LINES) do
    local pat, order = R.compile(rawget(_G, l[1]))
    if pat then compiled[#compiled + 1] = { pat = pat, order = order, line = l } end
  end
  return compiled
end
R.lines = lines

--- One CHAT_MSG_LOOT line -> the event it makes (or nil when it isn't one we read).
function R.readLoot(text)
  if type(text) ~= "string" then return nil end
  for _, c in ipairs(lines()) do
    local a = args(text, c.pat, c.order)
    if a then
      local l = c.line
      local id, name, quality = item(a[l.item])
      if id then
        local whoName = l.self and UnitName("player") or (l.who and a[l.who]) or nil
        local whoGuid = l.self and UnitGUID("player") or whoIs(whoName)
        if l[2] == "loot" then
          return { k = "LOOT", o = id, h = tonumber(l.count and a[l.count]) or 1, d = join(whoGuid, whoName, name, quality) }
        end
        return { k = "ROLL", o = id, d = join(l[2], whoGuid, whoName, l.roll and a[l.roll] or "") }
      end
    end
  end
  if text:find("|Hitem:") then return { k = "LOOTMSG", d = text:sub(1, R.MAX_LINE) } end
  return nil
end

local randomPat, randomOrder
function R.readRandom(text)
  if type(text) ~= "string" then return nil end
  if not randomPat then randomPat, randomOrder = R.compile(rawget(_G, "RANDOM_ROLL_RESULT")) end
  local a = randomPat and args(text, randomPat, randomOrder)
  if not a then return nil end
  return { k = "ROLL", d = join("random", whoIs(a[1]), a[1], a[2], a[3], a[4]) }
end

-- What died, without the combat log: this game build doesn't give addons COMBAT_LOG_EVENT_UNFILTERED, and merely
-- registering it is an action "only available to the Blizzard UI" (a popup in game). So a death is seen on a unit
-- the toon can see: a groupmate (party1..4, raid1..40, the player) or a mob as a nameplate, target, focus, mouseover
-- or a groupmate's target, when its health changes and it's dead. Mobs nobody had a plate or a target on are missed.
local counted = {}    -- mob guids logged as killed this run
local groupDead = {}  -- groupmates dead now (a death is logged when one goes from alive to dead)

local function parts(guid)
  local f = {}
  for part in guid:gmatch("[^%-]+") do f[#f + 1] = part end
  return f
end

function R.checkUnit(u)
  if not UnitIsDead then return end
  local g = UnitGUID(u)
  if not g then return end
  local kind = g:match("^(%a+)%-")
  local dead = UnitIsDead(u) and true or false
  if kind == "Player" then
    if not byGuid[g] then return end
    local was = groupDead[g]
    groupDead[g] = dead or nil
    if dead and not was and not (UnitIsFeignDeath and UnitIsFeignDeath(u)) then
      emit({ k = "DEATH", d = join(g, UnitName(u)) })
    end
  elseif (kind == "Creature" or kind == "Vehicle") and dead and not counted[g] then
    -- friendly ones (an escort, a summoned helper) aren't kills
    if UnitIsFriend and UnitIsFriend("player", u) then return end
    counted[g] = true
    local f = parts(g)
    emit({ k = "KILL", o = tonumber(f[6]), d = join((f[5] or "") .. "-" .. (f[7] or ""), UnitName(u)) })
  end
end

-- Kills are only seen on mobs with a nameplate or a target, so on the way into a dungeon or raid with enemy nameplates
-- off, one line says so (the game's setting is only read, never changed). /cl plates stops the line.
R.PLATE_HINT_DELAY = 3
function R.platesOn()
  local get = (C_CVar and C_CVar.GetCVar) or GetCVar
  if not get then return nil end
  local ok, v = pcall(get, "nameplateShowEnemies")
  if not ok or v == nil then return nil end
  return v == "1" or v == true
end
function R.hintOn() local db = C.db() return not (db and db.ui and db.ui.noPlateHint) end
function R.setHint(on)
  local db = C.db()
  db.ui.noPlateHint = not on or nil
  U.say(on and "in dungeons and raids Crewlog reminds you when enemy nameplates are off."
    or "no more reminders about enemy nameplates (/cl plates turns them back on).")
end
local function plateHint()
  if C.inst() and R.hintOn() and R.platesOn() == false then
    U.say("enemy nameplates are off: turn them on (V) so the run log sees what you kill. |cffF2C25B/cl plates|r stops this reminder.")
  end
end

C.onInstance = function()
  counted, groupDead = {}, {}
  R.noteGroup(true)
  C_Timer.After(R.PLATE_HINT_DELAY, plateHint)
end

local function onUnit(u)
  if not C.inst() or type(u) ~= "string" then return end
  knowGroup()
  -- pcall: if the game hides a unit's state from addons (a "secret" value), this must not break anything else
  pcall(R.checkUnit, u)
end

R.handlers = {
  GROUP_ROSTER_UPDATE = function() if C.inst() then U.debounce("runGroup", R.GROUP_DEBOUNCE, R.noteGroup) end end,
  UNIT_HEALTH = onUnit,
  UNIT_FLAGS = onUnit,
  PLAYER_DEAD = function() onUnit("player") end,
  PLAYER_ALIVE = function() onUnit("player") end,
  PLAYER_UNGHOST = function() onUnit("player") end,
  START_LOOT_ROLL = function(rollID)
    if not C.inst() then return end
    local link = GetLootRollItemLink and GetLootRollItemLink(rollID)
    local id = item(link)
    if id then emit({ k = "ROLL", o = id, d = join("start", "", "", rollID) }) end
  end,
  CHAT_MSG_LOOT = function(text)
    if not C.inst() then return end
    knowGroup()
    local ev = R.readLoot(text)
    if ev then emit(ev) end
  end,
  CHAT_MSG_SYSTEM = function(text)
    if not C.inst() then return end
    knowGroup()
    local ev = R.readRandom(text)
    if ev then emit(ev) end
  end,
}
for ev, fn in pairs(R.handlers) do C.handlers[ev] = fn end

--- For /cl debug: which of the run report's sources this game build has.
function R.debugLine()
  local have = function(v) return v and "yes" or "no" end
  return string.format("run log: deaths %s · loot lines %d/%d · rolls %s · /roll %s",
    have(UnitIsDead), #lines(), #R.LINES, have(GetLootRollItemLink),
    have(rawget(_G, "RANDOM_ROLL_RESULT")))
end

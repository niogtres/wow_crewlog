-- Small pure helpers. No WoW frames here, so everything runs under plain Lua 5.1 in tests.
local _, ns = ...
local U = {}
ns.U = U

-- The addon's colours.
U.C = {
  GOLD = "|cffE3A21A",
  MUTED = "|cff8FA39C",
  TEAL = "|cff6DCFC4",
  WHITE = "|cffFFFFFF",
  SOON = "|cffF2C25B",
}

--- One line in chat.
function U.say(msg) DEFAULT_CHAT_FRAME:AddMessage(U.C.GOLD .. "[Crewlog]|r " .. msg) end

--- What the Crewlog app wrote for this account (nil before the first sync).
function U.inbox() return rawget(_G, "Crewlog_Inbox") end

--- Whether a journal from the Inbox has this toon in it.
function U.inJournal(j, guid)
  for _, t in ipairs((j and j.toons) or {}) do if t.guid == guid then return true end end
  return false
end

function U.onOff(x) return x and "on" or "off" end

--- A value from the game, or nil when the game keeps it secret (in instances, unit GUIDs and names can be "secret
--- values": comparing them, using them as table keys or string-matching them throws). Secret counts as unknown.
function U.plain(v)
  local isSecret = rawget(_G, "issecretvalue")
  if isSecret and isSecret(v) then return nil end
  return v
end

--- "just now", "5 min ago", "2 h ago", "3 days ago"; "never" for nil or 0.
function U.ago(t)
  if not t or t == 0 then return "never" end
  local d = U.now() - t
  if d < 90 then return "just now" end
  if d < 3600 then return math.floor(d / 60) .. " min ago" end
  if d < 86400 then return math.floor(d / 3600) .. " h ago" end
  return math.floor(d / 86400) .. " days ago"
end

--- How old the crew data from the app is, as one line.
function U.inboxAge(t)
  if not t or t == 0 then return "No crew data from the Crewlog app yet: is it running?" end
  return "Crew data from the app: " .. U.ago(t)
end

U.SYNC_HINT = "Shift-click the compass (or pick Sync now in its menu) to sync"

--- A quest's progress, one wording everywhere. Live party quests carry their objectives (o = { {h, n}, ... }); journal
--- quests from the app carry done/total, which count objectives. One objective: "3/8"; several: "2/3 objectives".
function U.progressText(q)
  if q.ready then return U.C.GOLD .. "ready to turn in|r" end
  if type(q.o) == "table" then
    if #q.o == 1 then return string.format("%d/%d", q.o[1].h or 0, q.o[1].n or 0) end
    if #q.o > 1 then
      local done = 0
      for _, o in ipairs(q.o) do if (o.h or 0) >= (o.n or 0) then done = done + 1 end end
      return string.format("%d/%d objectives", done, #q.o)
    end
    return "on it"
  end
  local total = tonumber(q.total) or 0
  if total > 0 then return string.format("%d/%d objective%s", tonumber(q.done) or 0, total, total == 1 and "" or "s") end
  return "on it"
end

function U.now()
  return (GetServerTime and GetServerTime()) or time()
end

-- Split on a single literal character. GUID fields are never empty, so gmatch is fine.
function U.split(s, sep)
  local out = {}
  for part in string.gmatch(s, "[^%" .. sep .. "]+") do out[#out + 1] = part end
  return out
end

-- "Creature-0-58868-1-14556280-3143-82878CE44C" -> 3143, "npc"
-- "GameObject-0-...-<id>-<spawn>"                -> id,   "object"
function U.parseUnitGuid(guid)
  if type(guid) ~= "string" then return nil end
  local p = U.split(guid, "-")
  local kind = p[1]
  if kind == "Creature" or kind == "Vehicle" then return tonumber(p[6]), "npc" end
  if kind == "GameObject" then return tonumber(p[6]), "object" end
  return nil
end

-- "Player-6949-0A1B2C3D" -> 6949 (Forever returns "" from GetRealmName, the GUID still has the realm id)
function U.realmIdFromPlayerGuid(guid)
  if type(guid) ~= "string" then return nil end
  local p = U.split(guid, "-")
  if p[1] ~= "Player" then return nil end
  return tonumber(p[2])
end

function U.round(x, places)
  if type(x) ~= "number" then return nil end
  local m = 10 ^ (places or 3)
  return math.floor(x * m + 0.5) / m
end

-- Order-dependent 32-bit polynomial hash of a sorted id list. Pure arithmetic (no bit library),
-- exact in doubles because h * 31 + id stays far below 2^53.
function U.hashIds(ids)
  local h = 7
  for i = 1, #ids do h = (h * 31 + ids[i]) % 4294967296 end
  return string.format("%08x", h)
end

-- Insert into a sorted array of numbers; returns true when it was not there yet.
function U.sortedInsert(list, value)
  local lo, hi = 1, #list
  while lo <= hi do
    local mid = math.floor((lo + hi) / 2)
    local v = list[mid]
    if v == value then return false end
    if v < value then lo = mid + 1 else hi = mid - 1 end
  end
  table.insert(list, lo, value)
  return true
end

function U.copySorted(ids)
  local out = {}
  for i = 1, #ids do out[i] = ids[i] end
  table.sort(out)
  return out
end

function U.newId()
  local t = {}
  for i = 1, 32 do t[i] = string.format("%x", math.random(0, 15)) end
  return table.concat(t)
end

-- Debounce by key on C_Timer: only the last call within `delay` seconds runs.
local tokens = {}
function U.debounce(key, delay, fn)
  tokens[key] = (tokens[key] or 0) + 1
  local mine = tokens[key]
  C_Timer.After(delay, function()
    if tokens[key] == mine then fn() end
  end)
end

-- "5/10 Mottled Boar slain" or "Mottled Boar slain: 5/10" -> "Mottled Boar slain" (the counts live in h/n).
function U.objectiveLabel(text)
  if type(text) ~= "string" or text == "" then return nil end
  local s = text:gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("%s*:%s*%d+%s*/%s*%d+%s*$", "")
  if s == "" then return nil end
  return U.trim(s, 120)
end

function U.trim(s, max)
  if type(s) ~= "string" then return nil end
  if #s > max then return s:sub(1, max) end
  return s
end

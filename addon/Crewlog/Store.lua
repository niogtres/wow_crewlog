-- CrewlogDB: the SavedVariables schema (docs/DESIGN.md §5.3). Account-wide, one record per character GUID.
local _, ns = ...
local U = ns.U
local S = {}
ns.Store = S

S.SCHEMA = 1
S.MAX_EVENTS = 20000

local function migrate(db)
  -- schema 1 is the first; future migrations go here as `if db.schema == 1 then ... db.schema = 2 end`.
  db.schema = db.schema or S.SCHEMA
end

function S.init(sv, addonVersion)
  local db = type(sv) == "table" and sv or {}
  migrate(db)
  db.installId = db.installId or U.newId()
  db.addonVersion = addonVersion
  db.chars = db.chars or {}
  db.events = db.events or {}
  db.harvest = db.harvest or {}
  db.harvest.quests = db.harvest.quests or {}
  db.harvest.offers = db.harvest.offers or {}
  return db
end

function S.char(db, guid)
  local rec = db.chars[guid]
  if not rec then
    rec = { seq = 0, completed = {}, log = {} }
    db.chars[guid] = rec
  end
  return rec
end

-- Append one event for a character. `ev` carries k (kind) plus kind-specific short fields.
function S.append(db, guid, ev)
  local rec = S.char(db, guid)
  rec.seq = rec.seq + 1
  ev.c = guid
  ev.s = rec.seq
  ev.t = ev.t or U.now()
  local events = db.events
  events[#events + 1] = ev
  -- Safety valve: drop the oldest. The next snapshot still carries the truth.
  local over = #events - S.MAX_EVENTS
  if over > 0 then
    for _ = 1, over do table.remove(events, 1) end
    db.droppedEvents = (db.droppedEvents or 0) + over
  end
  return ev
end

-- Drop what the server has acknowledged (ack arrives through the Inbox addon on /reload).
-- inbox.ack[guid] = highest seq stored server-side; inbox.harvestAck = time of the newest harvest entry stored.
function S.prune(db, inbox)
  if type(inbox) ~= "table" then return 0, 0 end
  local ack = type(inbox.ack) == "table" and inbox.ack or {}
  local kept, droppedEv = {}, 0
  for _, ev in ipairs(db.events) do
    local a = ack[ev.c]
    if a and ev.s <= a then droppedEv = droppedEv + 1 else kept[#kept + 1] = ev end
  end
  db.events = kept
  local droppedH = 0
  local hAck = tonumber(inbox.harvestAck)
  if hAck then
    for qid, h in pairs(db.harvest.quests) do
      if (h.t or 0) <= hAck then db.harvest.quests[qid] = nil; droppedH = droppedH + 1 end
    end
    for npc, o in pairs(db.harvest.offers or {}) do
      if (o.t or 0) <= hAck then db.harvest.offers[npc] = nil; droppedH = droppedH + 1 end
    end
  end
  return droppedEv, droppedH
end

-- Toons deleted on the website (inbox.forget[guid] = unix time of the deletion): drop their record and unsent
-- events, so the app stops sending them. Never the toon being played, nor one played after it was deleted: that
-- toon still exists, and its next sync brings it back.
function S.forget(db, inbox, playing)
  if type(inbox) ~= "table" or type(inbox.forget) ~= "table" then return 0 end
  local gone, n = {}, 0
  for guid, t in pairs(inbox.forget) do
    local rec = db.chars[guid]
    if rec and guid ~= playing and (tonumber(rec.lastSeen) or 0) <= (tonumber(t) or 0) then
      db.chars[guid] = nil
      gone[guid] = true
      n = n + 1
    end
  end
  if n > 0 then
    local kept = {}
    for _, ev in ipairs(db.events) do if not gone[ev.c] then kept[#kept + 1] = ev end end
    db.events = kept
  end
  return n
end

function S.pendingCount(db)
  local n = 0
  for _ in pairs(db.harvest.quests) do n = n + 1 end
  for _ in pairs(db.harvest.offers or {}) do n = n + 1 end
  return #db.events, n
end

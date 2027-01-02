-- Store.lua: dropping what the server has acknowledged, and forgetting toons deleted on the website.
-- Run from the repo root: lua5.1 addon/tests/store_test.lua
dofile("addon/tests/harness.lua")

local passed, failed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end

local ns = {}
assert(loadfile("addon/Crewlog/Util.lua"))("Crewlog", ns)
assert(loadfile("addon/Crewlog/Store.lua"))("Crewlog", ns)
local S = ns.Store

local function fresh()
  local db = S.init(nil, "test")
  db.chars["Player-1-A"] = { seq = 2, completed = {}, log = {}, lastSeen = 1000 }   -- deleted in game, gone from the site
  db.chars["Player-1-B"] = { seq = 1, completed = {}, log = {}, lastSeen = 1000 }   -- the toon being played
  db.chars["Player-1-C"] = { seq = 1, completed = {}, log = {}, lastSeen = 3000 }   -- played after it was deleted
  db.chars["Player-1-D"] = { seq = 1, completed = {}, log = {}, lastSeen = 1000 }   -- not deleted
  db.events = { { c = "Player-1-A", s = 1 }, { c = "Player-1-A", s = 2 }, { c = "Player-1-D", s = 1 } }
  return db
end

local db = fresh()
local inbox = { forget = { ["Player-1-A"] = 2000, ["Player-1-B"] = 2000, ["Player-1-C"] = 2000, ["Player-1-X"] = 2000 } }
check(S.forget(db, inbox, "Player-1-B") == 1, "one toon forgotten")
check(db.chars["Player-1-A"] == nil, "the deleted toon's record is gone")
check(db.chars["Player-1-B"] ~= nil, "never the toon being played")
check(db.chars["Player-1-C"] ~= nil, "nor one played after it was deleted")
check(db.chars["Player-1-D"] ~= nil, "others stay")
check(#db.events == 1 and db.events[1].c == "Player-1-D", "the deleted toon's unsent events go too")
check(S.forget(db, inbox, "Player-1-B") == 0, "a second time forgets nothing")

db = fresh()
check(S.forget(db, nil, "Player-1-B") == 0 and S.forget(db, { ack = {} }, "Player-1-B") == 0, "no inbox, or an old one without forget: nothing happens")
check(db.chars["Player-1-A"] ~= nil, "and everything stays")

print(string.format("store_test: %d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

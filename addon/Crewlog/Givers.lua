-- At quest givers (both opt-in, off to start): accept the quest a quest giver offers you and turn in a finished one,
-- with the crew in mind. A turn-in waits while a crewmate on the same quest isn't done yet (live party, or a journal
-- mate of the toon you play), so you stay in step; Crewlog says who you're waiting for and the Complete button is
-- yours to click. A low-level quest is taken only when your crew has it too. Only a window you opened yourself, and
-- one thing per quest per conversation; Shift held as you talk leaves that conversation to you.
local _, ns = ...
local U = ns.U
local Givers = {}
ns.Givers = Givers

local GOLD = U.C.GOLD
local say, inbox = U.say, U.inbox

local QUEST_ITEM_CLASS = 12   -- Enum.ItemClass.Questitem
-- Quest tags you'd want to decide on yourself (Enum.QuestTag: group, PvP, raid, dungeon, heroic, raid 10/25).
local TAGS = { [1] = "a group quest", [41] = "a PvP quest", [62] = "a raid quest", [81] = "a dungeon quest", [85] = "a heroic quest",
  [88] = "a raid quest", [89] = "a raid quest" }

local db, myGuid
local talk = {}      -- this conversation: byHand (Shift), done[kind .. id]
local waiting = {}   -- what we clicked and wait for the game to confirm: accept, turnin = { id, title }

local function call(fn, ...) if type(fn) == "function" then return fn(...) end end

-- What went as planned ("accepted X"): said unless the player asked for quiet (db.ui.quiet).
local function routine(msg) if not (db and db.ui.quiet) then say(msg) end end

function Givers.acceptOn() return db ~= nil and db.ui.autoAccept == true end
function Givers.turnInOn() return db ~= nil and db.ui.autoTurnIn == true end

function Givers.setAccept(on)
  db.ui.autoAccept = on or nil
  say(on and "quests a quest giver offers you are accepted (not group, PvP, escort or low-level ones your crew doesn't have); hold Shift as you talk to decide yourself."
    or "you accept quests yourself again.")
end

function Givers.setTurnIn(on)
  db.ui.autoTurnIn = on or nil
  say(on and "finished quests are turned in, unless they cost gold or items, offer a choice of rewards, or a crewmate on them isn't done yet; hold Shift as you talk to do it yourself."
    or "you turn in quests yourself again.")
end

-- Once per quest per conversation, so a page that comes back never loops.
local function once(kind, id)
  talk.done = talk.done or {}
  local key = kind .. ":" .. tostring(id or 0)
  if talk.done[key] then return false end
  talk.done[key] = true
  return true
end

local function byHand()
  if call(IsShiftKeyDown) then talk.byHand = true end
  return talk.byHand or call(UnitIsAFK, "player") and true or false
end

local function title() return call(GetTitleText) or "the quest" end
local function name(t) return GOLD .. t .. "|r" end

-- Crew ----------------------------------------------------------------------------------------------------------------

--- Crewmates on this quest who aren't done with it yet: { "Brogg 3/8", … }. Live party first (fresh to the second;
--- one that has gone quiet says how old its news is), then journal mates of the toon you play (as of their last sync).
function Givers.notDone(questId, guid)
  local out, seen = {}, { [guid or ""] = true }
  local Live = ns.Live
  for _, e in ipairs(Live and Live.list() or {}) do
    seen[e.guid] = true
    local q = e.peer.quests and e.peer.quests[questId]
    if q and not q.ready then
      local stale = not Live.fresh(e.peer)
      out[#out + 1] = (e.peer.name or "?") .. " " .. U.progressText(q) .. (stale and (" (as of " .. U.ago(e.peer.at) .. ")") or "")
    end
  end
  for _, t in ipairs(ns.Crew.mates(inbox(), guid)) do
    if not seen[t.guid] then
      for _, q in ipairs(t.quests or {}) do
        if q.id == questId and not q.ready then
          local age = (t.updated or 0) > 0 and (" (as of their last sync, " .. U.ago(t.updated) .. ")") or " (as of their last sync)"
          out[#out + 1] = (t.name or "?") .. " " .. U.progressText(q) .. age
        end
      end
    end
  end
  return out
end

-- Someone in your crew has this quest (in their log), live or in the journal.
local function crewHas(questId)
  for _, e in ipairs(ns.Live and ns.Live.list() or {}) do
    if e.peer.quests and e.peer.quests[questId] then return true end
  end
  return #ns.Crew.onQuest(inbox(), myGuid, questId) > 0
end

-- Accepting ------------------------------------------------------------------------------------------------------------

-- Why an offered quest is yours to decide, or nil.
function Givers.whyNotAccept(id)
  local npc = U.plain(call(UnitGUID, "questnpc")) or U.plain(call(UnitGUID, "npc"))
  if type(npc) == "string" and npc:find("^Player%-") then return "another player shared it" end
  if call(QuestFlagsPVP) then return "it flags you for PvP" end
  local Q = C_QuestLog or {}
  local tag = id and call(Q.GetQuestTagInfo, id)
  if type(tag) == "table" and TAGS[tag.tagID] then return "it's " .. TAGS[tag.tagID] end
  if (tonumber(call(GetSuggestedGroupSize)) or 0) > 1 then return "it's meant for a group" end
  local text = (call(GetObjectiveText) or "") .. " " .. (call(GetQuestText) or "")
  if text:lower():find("%f[%a]escort") then return "it's an escort quest" end
  if id and call(Q.IsQuestTrivial, id) and not crewHas(id) then return "it's low-level and nobody in your crew has it" end
  local _, inLog = call(Q.GetNumQuestLogEntries)
  local max = tonumber(call(Q.GetMaxNumQuestsCanAccept))
  if max and inLog and inLog >= max then return "your quest log is full" end
  return nil
end

local function offered()
  if byHand() or not Givers.acceptOn() then return end
  if call(QuestGetAutoAccept) then return end   -- the game took it already; its button only closes the page
  local id = call(GetQuestID)
  if id and call(C_QuestLog and C_QuestLog.IsOnQuest, id) then return end
  if not once("accept", id) then return end
  local why = Givers.whyNotAccept(id)
  if why then say(name(title()) .. " is yours to accept: " .. why .. ".") return end
  waiting.accept = { id = id, title = title() }
  AcceptQuest()
end

-- Turning in -----------------------------------------------------------------------------------------------------------

local function questItemClass()
  return (type(Enum) == "table" and type(Enum.ItemClass) == "table" and Enum.ItemClass.Questitem) or QUEST_ITEM_CLASS
end

-- What handing in costs besides quest items: "gold", "a currency", "items" (cloth, ore: your call), or nil.
local function costs()
  if (tonumber(call(GetQuestMoneyToGet)) or 0) > 0 then return "gold" end
  if (tonumber(call(GetNumQuestCurrencies)) or 0) > 0 then return "a currency" end
  for i = 1, tonumber(call(GetNumQuestItems)) or 0 do
    local itemID = select(6, call(GetQuestItemInfo, "required", i))
    local classID = itemID and select(6, call(C_Item and C_Item.GetItemInfoInstant, itemID))
    if classID ~= questItemClass() then return "items that aren't quest items" end
  end
  return nil
end

local function freeSlots()
  local C = C_Container
  if not (C and C.GetContainerNumFreeSlots) then return nil end
  local free = 0
  for bag = 0, tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4 do
    local n, kind = C.GetContainerNumFreeSlots(bag)
    if (tonumber(kind) or 0) == 0 then free = free + (tonumber(n) or 0) end
  end
  return free
end

-- The crew check: true (and says so) when the turn-in waits for a crewmate.
local function crewWaits(id)
  local who = Givers.notDone(id, myGuid)
  if #who == 0 then return false end
  say(name(title()) .. " waits for your crew: " .. table.concat(who, ", ") .. ". Click Complete yourself to go ahead.")
  return true
end

local function progress()   -- the "bring me" page: Continue when it's done and costs nothing but quest items
  if byHand() or not Givers.turnInOn() or not call(IsQuestCompletable) then return end
  local id = call(GetQuestID)
  if not once("progress", id) then return end
  local cost = costs()
  if cost then say(name(title()) .. " is yours to hand in: it takes " .. cost .. ".") talk.left = id return end
  if crewWaits(id) then talk.left = id return end
  CompleteQuest()
end

local function complete()   -- the reward page
  if byHand() or not Givers.turnInOn() then return end
  local id = call(GetQuestID)
  if talk.left == id or not once("reward", id) then return end
  if (tonumber(call(GetQuestMoneyToGet)) or 0) > 0 then return end
  local choices = tonumber(call(GetNumQuestChoices)) or 0
  if choices > 1 then say(name(title()) .. ": pick your reward.") return end
  local need = (tonumber(call(GetNumQuestRewards)) or 0) + (choices > 0 and 1 or 0)
  local free = freeSlots()
  if need > 0 and free and free < need then say(name(title()) .. " waits: make room in your bags for its rewards.") return end
  if crewWaits(id) then return end
  waiting.turnin = { id = id, title = title() }
  GetQuestReward(choices)
end

-- Greetings: straight to your finished quest, or the only new one, when the quest giver offers nothing but quests --------

local function gossip()
  if byHand() then return end
  local G = C_GossipInfo
  if not G or call(G.ForceGossip) then return end
  local options = call(G.GetOptions)
  if type(options) == "table" and #options > 0 then return end   -- a vendor, trainer, flight master: your pick
  if Givers.turnInOn() then
    for _, q in ipairs(call(G.GetActiveQuests) or {}) do
      if q.isComplete and once("greet", q.questID) then G.SelectActiveQuest(q.questID) return end
    end
  end
  local avail = call(G.GetAvailableQuests) or {}
  if Givers.acceptOn() and #avail == 1 and once("greet", avail[1].questID) then G.SelectAvailableQuest(avail[1].questID) end
end

local function greeting()   -- QUEST_GREETING: a quest giver with only quests, numbered
  if byHand() then return end
  if Givers.turnInOn() then
    for i = 1, tonumber(call(GetNumActiveQuests)) or 0 do
      local _, isComplete = call(GetActiveTitle, i)
      if isComplete and once("greet", call(GetActiveQuestID, i) or -i) then SelectActiveQuest(i) return end
    end
  end
  if Givers.acceptOn() and (tonumber(call(GetNumAvailableQuests)) or 0) == 1 and once("greet", "avail") then SelectAvailableQuest(1) end
end

local handlers = {
  QUEST_DETAIL = offered,
  QUEST_PROGRESS = progress,
  QUEST_COMPLETE = complete,
  GOSSIP_SHOW = gossip,
  QUEST_GREETING = greeting,
  QUEST_ACCEPTED = function(id)
    local w = waiting.accept
    if w and w.id == id then waiting.accept = nil; routine("accepted " .. name(w.title) .. ".") end
  end,
  QUEST_TURNED_IN = function(id)
    local w = waiting.turnin
    if w and w.id == id then waiting.turnin = nil; routine("turned in " .. name(w.title) .. ".") end
  end,
  QUEST_FINISHED = function() talk = {} end,
  GOSSIP_CLOSED = function(continuing) if not continuing then talk = {} end end,
}

function Givers.Start(database, guid)
  db, myGuid = database, guid
  local f = CreateFrame("Frame")
  for ev in pairs(handlers) do f:RegisterEvent(ev) end
  f:SetScript("OnEvent", function(_, ev, ...) handlers[ev](...) end)
end

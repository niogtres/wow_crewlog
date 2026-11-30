-- The crew in game. Party members running Crewlog show live (Live.lua, within seconds); everyone else in your
-- journals comes from the Inbox the Crewlog app writes (as fresh as their last sync and your last /reload).
local ADDON, ns = ...
local U = ns.U
local Crew = {}
ns.Crew = Crew

local GOLD, MUTED, TEAL, WHITE = U.C.GOLD, U.C.MUTED, U.C.TEAL, U.C.WHITE
local inbox, ago = U.inbox, U.ago

-- Quest ids in the current character's log.
function Crew.myQuests()
  local mine = {}
  if not C_QuestLog or not C_QuestLog.GetNumQuestLogEntries then return mine end
  for i = 1, C_QuestLog.GetNumQuestLogEntries() or 0 do
    local info = C_QuestLog.GetInfo(i)
    if info and not info.isHeader and info.questID then mine[info.questID] = true end
  end
  return mine
end

-- Crewmates: the other toons in the journals the toon you're playing is in, deduplicated. Journals of your other
-- toons don't count: their crews aren't this toon's.
function Crew.mates(data, myGuid)
  local seen, list = {}, {}
  for _, j in ipairs((data and data.journals) or {}) do
    for _, t in ipairs(U.inJournal(j, myGuid) and j.toons or {}) do
      if t.guid ~= myGuid and not seen[t.guid] then
        seen[t.guid] = true
        list[#list + 1] = t
      end
    end
  end
  return list
end

-- Who else is on this quest.
function Crew.onQuest(data, myGuid, questId)
  local who = {}
  for _, t in ipairs(Crew.mates(data, myGuid)) do
    for _, q in ipairs(t.quests or {}) do
      if q.id == questId then who[#who + 1] = { toon = t, quest = q } end
    end
  end
  return who
end

-- Party members running Crewlog, live. live = Live.list() entries { guid, peer }.
local function liveLines(out, live, myQuests)
  out[#out + 1] = GOLD .. "Live in your group|r"
  for _, e in ipairs(live) do
    local p = e.peer
    local name = (ns.Live and ns.Live.hex(e.guid) or WHITE) .. (p.name or "?") .. "|r"
    local ids = {}
    for id in pairs(p.quests) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b)
      local sa, sb = myQuests and myQuests[a] and 0 or 1, myQuests and myQuests[b] and 0 or 1
      if sa ~= sb then return sa < sb end
      return a < b
    end)
    out[#out + 1] = string.format("  %s %s(lvl %s · %d quest%s · %s)|r", name, MUTED, tostring(p.level or "?"), #ids, #ids == 1 and "" or "s",
      ns.Live.seen(p) or "just now")
    if #ids == 0 then out[#out + 1] = MUTED .. "      nothing in the quest log" end
    for _, id in ipairs(ids) do
      local q = p.quests[id]
      local shared = myQuests and myQuests[id]
      out[#out + 1] = string.format("      %s%s|r  %s%s", shared and GOLD or "", q.title or ("Quest " .. id), U.progressText(q),
        shared and (TEAL .. "  · you too|r") or "")
    end
  end
  out[#out + 1] = " "
end

-- Text lines for the crew window: the live party first, then per journal each toon and its quests;
-- quests you share are gold. Toons shown live are not repeated under their journal.
function Crew.lines(data, myGuid, myQuests, live)
  local out = {}
  live = live or {}
  local isLive = {}
  for _, e in ipairs(live) do isLive[e.guid] = true end
  if #live > 0 then liveLines(out, live, myQuests) end
  local journals = (data and data.journals) or {}
  if #journals == 0 then
    if #live > 0 then return out end
    out[#out + 1] = MUTED .. "You're not in a journal yet, or the Crewlog app hasn't synced since you joined."
    out[#out + 1] = MUTED .. "Create or join one on the Crewlog website. " .. U.SYNC_HINT .. "."
    return out
  end
  for _, j in ipairs(journals) do
    out[#out + 1] = GOLD .. (j.title or "Journal") .. "|r"
    local any = false
    for _, t in ipairs(j.toons or {}) do
      if t.guid ~= myGuid and isLive[t.guid] then
        any = true
        out[#out + 1] = string.format("  %s%s|r %s(live above)|r", WHITE, t.name or "?", MUTED)
      elseif t.guid ~= myGuid then
        any = true
        local who = t.mine and "you" or (t.owner or "?")
        out[#out + 1] = string.format("  %s%s|r %s(lvl %s · %s · %s · synced %s)|r",
          WHITE, t.name or "?", MUTED, tostring(t.level or "?"), who, t.zone or "somewhere", ago(t.updated))
        local quests = t.quests or {}
        if #quests == 0 then out[#out + 1] = MUTED .. "      nothing in the quest log" end
        for _, q in ipairs(quests) do
          local shared = myQuests and myQuests[q.id]
          out[#out + 1] = string.format("      %s%s|r  %s%s", shared and GOLD or "", q.title or ("Quest " .. q.id), U.progressText(q),
            shared and (TEAL .. "  · you too|r") or "")
        end
      end
    end
    if not any then out[#out + 1] = MUTED .. "  Nobody else's toons are in this journal yet." end
    out[#out + 1] = " "
  end
  return out
end

-- Short summary for the minimap tooltip.
function Crew.tooltip(tt, myGuid)
  local live = ns.Live and ns.Live.list() or {}
  if #live > 0 then
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "In your group|r " .. MUTED .. string.format("%d with Crewlog, live", #live))
    for _, e in ipairs(live) do
      local n = 0
      for _ in pairs(e.peer.quests) do n = n + 1 end
      local seen = ns.Live.seen(e.peer)
      tt:AddLine(string.format("  %s%s|r · %d quest(s)%s", ns.Live.hex(e.guid), e.peer.name or "?", n,
        seen and (" " .. MUTED .. "· " .. seen .. "|r") or ""), 1, 1, 1)
    end
  end
  local data = inbox()
  local steps = ns.Next and ns.Next.stepsLeft(data, myGuid) or 0
  if steps > 0 then
    tt:AddLine(" ")
    tt:AddLine(GOLD .. "Get in step|r " .. MUTED .. string.format("%d thing%s to do on your own · Next up", steps, steps == 1 and "" or "s"))
  end
  local mates = Crew.mates(data, myGuid)
  if #mates == 0 then return end
  local mine = Crew.myQuests()
  local withYou = 0   -- crewmates who have at least one quest you have
  for _, t in ipairs(mates) do
    for _, q in ipairs(t.quests or {}) do if mine[q.id] then withYou = withYou + 1 break end end
  end
  tt:AddLine(" ")
  tt:AddLine(GOLD .. "Crew|r " .. MUTED .. string.format("%d toon(s) · %d on a quest you have", #mates, withYou))
  for i, t in ipairs(mates) do
    if i > 6 then tt:AddLine(MUTED .. string.format("  +%d more", #mates - 6)) break end
    tt:AddLine(string.format("  %s · %d quest(s) · %s", t.name or "?", #(t.quests or {}), t.zone or "somewhere"), 1, 1, 1)
  end
end

-- The window -------------------------------------------------------------------------------

local win, db
local function build()
  win = CreateFrame("Frame", "CrewlogCrewFrame", UIParent, "BasicFrameTemplateWithInset")
  win:SetSize(520, 460)
  local pos = db and db.ui and db.ui.crewPos
  if type(pos) == "table" and pos[1] then
    win:SetPoint(pos[1], UIParent, pos[2] or pos[1], tonumber(pos[3]) or 0, tonumber(pos[4]) or 0)
  else
    win:SetPoint("CENTER")
  end
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    if db and db.ui and type(point) == "string" then db.ui.crewPos = { point, rel, x, y } end
  end)
  win:SetFrameStrata("DIALOG")
  if type(win.TitleText) == "table" then win.TitleText:SetText("Crewlog · Crew") end
  tinsert(UISpecialFrames, "CrewlogCrewFrame") -- Escape closes it

  -- Two tabs: the crew (journal + live party) and Next up (what to pick up where you are).
  win.tabs = {}
  for i, def in ipairs({ { "crew", "Crew" }, { "next", "Next up" } }) do
    local b = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    b:SetSize(96, 22)
    b:SetPoint("TOPLEFT", 12 + (i - 1) * 100, -28)
    b:SetText(def[2])
    b:SetScript("OnClick", function() Crew.Show(win.guid, def[1]) end)
    win.tabs[def[1]] = b
  end

  local scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 12, -56)
  scroll:SetPoint("BOTTOMRIGHT", -30, 34)
  local body = CreateFrame("Frame", nil, scroll)
  body:SetSize(470, 10)
  scroll:SetScrollChild(body)
  win.text = body:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  win.text:SetPoint("TOPLEFT")
  win.text:SetWidth(470)
  win.text:SetJustifyH("LEFT")
  win.text:SetSpacing(3)
  win.body = body

  win.foot = win:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  win.foot:SetPoint("BOTTOMLEFT", 14, 12)
  win.foot:SetPoint("BOTTOMRIGHT", -14, 12)
  win.foot:SetJustifyH("LEFT")
end

function Crew.Show(myGuid, mode)
  if not win then build() end
  win.guid = myGuid
  win.mode = mode or win.mode or "crew"
  -- The active tab is lit (a disabled button would look greyed out, i.e. inactive).
  for name, b in pairs(win.tabs or {}) do
    if name == win.mode then b:LockHighlight() else b:UnlockHighlight() end
  end
  if type(win.TitleText) == "table" then win.TitleText:SetText(win.mode == "next" and "Crewlog · Next up" or "Crewlog · Crew") end
  local data = inbox()
  local lines = win.mode == "next" and ns.Next.currentLines(myGuid)
    or Crew.lines(data, myGuid, Crew.myQuests(), ns.Live and ns.Live.list() or {})
  win.text:SetText(table.concat(lines, "\n"))
  win.body:SetHeight(math.max(10, win.text:GetStringHeight() + 8))
  win.foot:SetText(U.inboxAge(data and data.generatedAt) .. " · " .. U.SYNC_HINT)
  win:Show()
end

-- Live party changes redraw the window while it's open.
function Crew.Refresh(myGuid)
  if win and win:IsShown() then Crew.Show(myGuid or win.guid, win.mode) end
end

-- So do changes to your own quest log (accepted, turned in, progress), once things settle.
Crew.QUEST_DEBOUNCE = 0.5
local questEvents = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "QUEST_LOG_UPDATE" }) do questEvents:RegisterEvent(e) end
questEvents:SetScript("OnEvent", function()
  if win and win:IsShown() then U.debounce("crewWindow", Crew.QUEST_DEBOUNCE, function() Crew.Refresh() end) end
end)

function Crew.Start(database) db = database end

function Crew.Toggle(myGuid, mode)
  if win and win:IsShown() and (mode == nil or mode == win.mode) then win:Hide() else Crew.Show(myGuid, mode) end
end

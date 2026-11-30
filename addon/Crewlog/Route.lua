-- A suggested route (the website's route map) on the world map, three stops at a time: the next three numbered stops,
-- each with the way there along the ground (green to the first, blue to the second, grey to the third, each thinner
-- than the one before), and an arrow (Arrow.lua) to the next one. Reaching a stop (or < and > on the arrow or the map's route bar) moves the arrow on and
-- the stops drawn with it. What to do at each stop is in its tooltip. Either a journal's route or the toon's own
-- ("Just me", the toon page's map). The Crewlog app writes the routes into Crewlog_Inbox; which one to show is picked
-- from the compass menu and kept per account (for "Just me" that is always the toon you're playing). Drawn only on the
-- route's own zone map.
local ADDON, ns = ...
local Route = {}
ns.Route = Route

local U = ns.U
local GOLD, MUTED = U.C.GOLD, U.C.MUTED
local TEMPLATE = "CrewlogRoutePinTemplate"
local db, provider, updateBar

local say, inbox = U.say, U.inbox

--- Key of the toon's own route in the saved choice; journals are kept by title.
Route.SOLO = "@me"

--- How many stops are drawn at a time.
Route.SHOWN = 3

--- The colour of the way to the first, second and third stop drawn.
Route.COLORS = {
  { 0.20, 0.80, 0.25 },   -- green: the next stop
  { 0.25, 0.55, 1.00 },   -- blue
  { 0.62, 0.62, 0.62 },   -- grey
}

--- How thick the way to each is (pixels, the coloured line; its dark casing is 3 wider): the next leg stands out,
--- so the legs differ by more than colour.
Route.THICKNESS = { 4, 3, 2 }
Route.CASING = 3

--- The routes this toon can show: its own first ("Just me"), then the journals it is in that came with a route from
--- the app: { { key, title, route }, ... }.
function Route.journals()
  local list = {}
  local me = ns.Collector and ns.Collector.guid()
  local box = inbox() or {}
  local own = me and box.routes and box.routes[me]
  if own and own.stops and #own.stops > 0 then list[1] = { key = Route.SOLO, title = "Just me", route = own } end
  for _, j in ipairs(box.journals or {}) do
    if j.route and j.route.stops and #j.route.stops > 0 and U.inJournal(j, me) then
      list[#list + 1] = { key = j.title, title = j.title, route = j.route }
    end
  end
  return list
end

local function find(key)
  for _, j in ipairs(Route.journals()) do
    if j.key == key then return j end
  end
end

--- The route being shown (nil when none is picked, or that one has no route right now).
function Route.current()
  local pick = db and db.ui.route
  local j = pick and find(pick)
  return j and j.route
end

function Route.selected() return db and db.ui.route end

local function refresh()
  if provider and provider:GetMap() then provider:RefreshAllData() end
  if ns.Arrow then ns.Arrow.update() end
  if updateBar then updateBar() end
end

-- Progress -----------------------------------------------------------------------------------------
-- The stop the arrow points to (at), kept per route: a new route (after a sync the website plans again from where you
-- are) starts over. The stops drawn slide along with it: that stop and the two after it.

local function signature(r)
  local a, b = r.stops[1], r.stops[#r.stops]
  return table.concat({ r.map or 0, #r.stops, a.place or "", a.x or 0, b.place or "", b.x or 0 }, "|")
end

--- from, at (1-based stop indexes; #stops + 1 once the route is done) for the route shown; nil when none. The first
--- stop drawn is the one the arrow points to, so the two are the same.
function Route.progress()
  local r = Route.current()
  if not r then return nil end
  local sig = signature(r)
  if db.ui.routeSig ~= sig then db.ui.routeSig, db.ui.routeFrom, db.ui.routeAt = sig, nil, 1 end
  local at = math.max(1, math.min(tonumber(db.ui.routeAt) or 1, #r.stops + 1))
  return at, at
end

--- The stops drawn now, up to three: { { stop, index, slot (1-3) }, ... }.
function Route.window()
  local r = Route.current()
  local from = Route.progress()
  local out = {}
  if not from then return out end
  for i = from, math.min(from + Route.SHOWN - 1, #r.stops) do out[#out + 1] = { stop = r.stops[i], index = i, slot = i - from + 1 } end
  return out
end

--- The stop the arrow points to and its index; nil when no route is shown or it's done.
function Route.target()
  local r = Route.current()
  local _, at = Route.progress()
  if r and at then return r.stops[at], at end
end

local function setProgress(at)
  db.ui.routeAt = at
  refresh()
end

--- The arrow's stop is reached (or ">"): on to the next one, and the stops drawn move along.
function Route.reached()
  local r = Route.current()
  local _, at = Route.progress()
  if not (at and r.stops[at]) then return end
  setProgress(at + 1)
  if at + 1 > #r.stops then say("that was the last stop of the route. Sync for a new one.") end
end

--- The arrow's "<": back to the stop before.
function Route.back()
  local _, at = Route.progress()
  if at and at > 1 then setProgress(at - 1) end
end

--- Where the arrow is on the route, for the arrow and the map's bar: "2 of 7", "done" once past the last stop.
function Route.stepText()
  local r = Route.current()
  local _, at = Route.progress()
  if not (r and at) then return nil end
  if at > #r.stops then return "done" end
  return at .. " of " .. #r.stops
end

-- The quest tracker in route order ("Sort quest tracker by route" in the compass menu, each time it's picked). The tracker lists the watched quests in
-- the order they were watched, so they are watched again in this order: the quests of the stops from the arrow's on,
-- as the route gets to them (the app sends each stop's quest IDs), then the other watched quests as they were. The
-- quests in your log for the next three stops are watched too, so the top of the tracker always shows what's next even
-- when it can't fit them all; other quests are only reordered, none dropped.

--- The quests to watch, in route order. route: the route; at: the arrow's stop; watched: quest IDs as watched now;
--- inLog(id): whether that quest is in the quest log (those of the next three stops get watched).
function Route.trackerOrder(route, at, watched, inLog)
  local isWatched, seen, out = {}, {}, {}
  for _, id in ipairs(watched) do isWatched[id] = true end
  for i = at, #route.stops do
    local next3 = i < at + Route.SHOWN
    for _, id in ipairs(route.stops[i].quests or {}) do
      if not seen[id] and (isWatched[id] or (next3 and inLog and inLog(id))) then seen[id] = true; out[#out + 1] = id end
    end
  end
  for _, id in ipairs(watched) do
    if not seen[id] then seen[id] = true; out[#out + 1] = id end
  end
  return out
end

--- Sorts the tracker for the route and stop shown now, and says so in chat; true when it changed the order.
function Route.sortTracker()
  local Q = C_QuestLog
  if not (Q and Q.GetNumQuestWatches and Q.GetQuestIDForQuestWatchIndex and Q.AddQuestWatch and Q.RemoveQuestWatch) then
    say("this game client can't reorder the quest tracker.")
    return false
  end
  if InCombatLockdown and InCombatLockdown() then say("can't sort the quest tracker in combat: try again after the fight."); return false end
  local r = Route.current()
  local _, at = Route.progress()
  if not (r and at) then return false end
  local watched = {}
  for i = 1, Q.GetNumQuestWatches() do
    local id = Q.GetQuestIDForQuestWatchIndex(i)
    if id then watched[#watched + 1] = id end
  end
  local inLog = Q.GetLogIndexForQuestID and function(id) return Q.GetLogIndexForQuestID(id) ~= nil end
  local want = Route.trackerOrder(r, at, watched, inLog)
  local same = #want == #watched
  for i, id in ipairs(want) do if watched[i] ~= id then same = false break end end
  if same then say("the quest tracker is already in route order."); return false end
  for _, id in ipairs(watched) do Q.RemoveQuestWatch(id) end
  -- Forever puts a newly watched quest at the top of the list (others at the bottom): watch the first two, see which
  -- came out on top, and watch the rest so the list ends up in route order either way.
  Q.AddQuestWatch(want[1])
  if want[2] then
    Q.AddQuestWatch(want[2])
    if Q.GetQuestIDForQuestWatchIndex(1) == want[2] then
      Q.RemoveQuestWatch(want[1]); Q.RemoveQuestWatch(want[2])
      for i = #want, 1, -1 do Q.AddQuestWatch(want[i]) end
    else
      for i = 3, #want do Q.AddQuestWatch(want[i]) end
    end
  end
  local added = #want - #watched
  say("quest tracker sorted by the route, from the arrow's stop on" ..
    (added > 0 and string.format(" (now also watching %d quest%s for the next stops).", added, added == 1 and "" or "s") or "."))
  return true
end

function Route.show(key)
  db.ui.route = key
  db.ui.routeSig = nil
  local j = find(key)
  local r = j and j.route
  local whose = key == Route.SOLO and "Your own" or ((j and j.title or key) .. "'s")
  if r then
    say(string.format("%s route is on your map: %d stop(s) in %s, three at a time, with an arrow to the next. Open the map (M) at %s.",
      whose, #r.stops, r.zone, r.zone))
  else
    say((key == Route.SOLO and "You have" or key .. " has") .. " no route right now.")
  end
  refresh()
end

function Route.clear()
  db.ui.route, db.ui.routeSig, db.ui.routeFrom, db.ui.routeAt = nil, nil, nil, nil
  say("route cleared from the map.")
  refresh()
end

-- Pins -------------------------------------------------------------------------------------------

CrewlogRoutePinMixin = CreateFromMixins and MapCanvasPinMixin and CreateFromMixins(MapCanvasPinMixin) or {}

function CrewlogRoutePinMixin:OnLoad()
  self:SetSize(22, 22)
  if self.SetScalingLimits then self:SetScalingLimits(1, 0.9, 1.3) end
  local ring = self:CreateTexture(nil, "BACKGROUND")
  ring:SetAllPoints()
  ring:SetColorTexture(0.09, 0.15, 0.19, 1)
  self.ring = ring
  local disc = self:CreateTexture(nil, "ARTWORK")
  disc:SetPoint("TOPLEFT", 3, -3)
  disc:SetPoint("BOTTOMRIGHT", -3, 3)
  disc:SetColorTexture(0.89, 0.64, 0.10, 1)
  if self.CreateMaskTexture then
    for _, tex in ipairs({ ring, disc }) do
      local mask = self:CreateMaskTexture()
      mask:SetAllPoints(tex)
      mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
      tex:AddMaskTexture(mask)
    end
  end
  self.label = self:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  self.label:SetPoint("CENTER", 0, 0)
  self.label:SetTextColor(0.03, 0.06, 0.07)
  -- Hover only: the map wires OnEnter/OnLeave to OnMouseEnter/OnMouseLeave itself (and asserts that a pin set none).
  if self.EnableMouseMotion then self:EnableMouseMotion(true) elseif self.EnableMouse then self:EnableMouse(true) end
end

-- Above every other pin on the map (the game's quest markers, other addons' pins), so the numbers can always be read.
-- The map gives each kind of pin an absolute frame level from its pin-level manager (2000 and up; quest markers among
-- the highest), and re-applies it on every move and zoom through ApplyFrameLevel. So we take the manager's top level
-- (PIN_FRAME_LEVEL_TOPMOST, the layer reserved for this) plus a margin, every time.
local ABOVE_TOP = 10

--- The frame level for our pins, from the map's pin-level manager: just above its highest layer.
function Route.topLevel(map)
  local mgr = map and map.GetPinFrameLevelsManager and map:GetPinFrameLevelsManager()
  local top = mgr and tonumber(mgr.maxLevel)
  if not top and mgr and mgr.GetValidFrameLevel then
    local ok, level = pcall(mgr.GetValidFrameLevel, mgr, "PIN_FRAME_LEVEL_TOPMOST", 1)
    top = ok and tonumber(level) or nil
  end
  return math.min((top or 2000) + ABOVE_TOP, 9000)
end

function CrewlogRoutePinMixin:ApplyFrameLevel()
  self:SetFrameLevel(Route.topLevel(self.GetMap and self:GetMap() or WorldMapFrame))
end

-- slot: 1-3, which of the stops drawn (its ring has the colour of the way there).
function CrewlogRoutePinMixin:OnAcquired(stop, x, y, slot)
  if not self.label then self:OnLoad() end
  self.stop = stop
  local c = Route.COLORS[slot or 0] or { 0.09, 0.15, 0.19 }
  if self.ring then self.ring:SetColorTexture(c[1], c[2], c[3], 1) end
  self.label:SetText(stop.n)
  self:SetPosition((x or stop.x) / 100, (y or stop.y) / 100)
  self:ApplyFrameLevel()
end

function CrewlogRoutePinMixin:OnMouseEnter()
  local s = self.stop
  if not s then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:AddLine(GOLD .. s.n .. ".|r " .. (s.place or ""), 1, 1, 1)
  for _, t in ipairs(s.tasks or {}) do GameTooltip:AddLine(t, 0.9, 0.93, 0.92, true) end
  local x, y = s.cx or s.x, s.cy or s.y
  GameTooltip:AddLine(MUTED .. string.format("%.1f, %.1f · Crewlog route|r", x, y))
  GameTooltip:Show()
end

function CrewlogRoutePinMixin:OnMouseLeave() GameTooltip:Hide() end

-- The provider: pins for the stops drawn, the way to each on the map canvas (so it zooms with it). -----------------

local lines = {}   -- { casing, core } per segment
local dashes = {}  -- { casing, core } per dash of a leg where it runs along an earlier one
local layer        -- the frame the lines are drawn in, over the map canvas

-- The lines get a frame of their own above everything the map draws (its explored-area overlays and quest markers
-- are frames on the canvas, which would cover lines drawn on the canvas itself), just under our stop pins.
local function lineLayer(map, canvas)
  if not layer or layer:GetParent() ~= canvas then
    layer = CreateFrame("Frame", nil, canvas)
    layer:SetAllPoints(canvas)
    if layer.EnableMouse then layer:EnableMouse(false) end
    lines, dashes = {}, {}
  end
  layer:SetFrameLevel(Route.topLevel(map) - 5)
  layer:Show()
  return layer
end

local function hideLines()
  for _, pair in ipairs(lines) do pair[1]:Hide(); pair[2]:Hide() end
  for _, pair in ipairs(dashes) do pair[1]:Hide(); pair[2]:Hide() end
end

local function clamp(v) return math.max(0, math.min(100, tonumber(v) or 0)) end

--- The way to each stop drawn, in zone coordinates: { { slot, { {x1, y1, x2, y2}, ... } }, ... }. Along the ground
--- where the website sent a path (around cliffs, mountains and water; a flight is a line of its own), else straight
--- from the stop before (nothing to the route's first stop without a path).
function Route.legs(stops, from)
  local out = {}
  for i = from, math.min(from + Route.SHOWN - 1, #stops) do
    local b, segs = stops[i], {}
    for _, line in ipairs(type(b.path) == "table" and b.path or {}) do
      if type(line) == "table" then
        for k = 3, #line - 1, 2 do
          segs[#segs + 1] = { clamp(line[k - 2]), clamp(line[k - 1]), clamp(line[k]), clamp(line[k + 1]) }
        end
      end
    end
    local a = stops[i - 1]
    if #segs == 0 and a then segs[1] = { a.x, a.y, b.x, b.y } end
    out[#out + 1] = { i - from + 1, segs }
  end
  return out
end

-- The same road both ways (to a stop and on from it): where a leg runs this close (pixels) to an earlier leg's line,
-- it's drawn as dashes over that line, so the road shows both colours in turn instead of one hiding the other.
Route.SHARED_PX = 6
Route.DASH_PX = 8

local function distToSeg(px, py, s, w, h)
  local ax, ay, bx, by = s[1] / 100 * w, s[2] / 100 * h, s[3] / 100 * w, s[4] / 100 * h
  local dx, dy = bx - ax, by - ay
  local len2 = dx * dx + dy * dy
  local t = len2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2)) or 0
  local qx, qy = ax + t * dx - px, ay + t * dy - py
  return math.sqrt(qx * qx + qy * qy)
end

--- Which segments of each leg run along an earlier leg (both ends and the middle within SHARED_PX of its line), on a
--- canvas w by h: { [leg] = { [segment] = true } }.
function Route.shared(legs, w, h)
  local out = {}
  for i = 2, #legs do
    local function near(px, py)
      for k = 1, i - 1 do
        for _, o in ipairs(legs[k][2]) do if distToSeg(px, py, o, w, h) <= Route.SHARED_PX then return true end end
      end
      return false
    end
    for j, seg in ipairs(legs[i][2]) do
      local ax, ay, bx, by = seg[1] / 100 * w, seg[2] / 100 * h, seg[3] / 100 * w, seg[4] / 100 * h
      if near(ax, ay) and near(bx, by) and near((ax + bx) / 2, (ay + by) / 2) then
        out[i] = out[i] or {}
        out[i][j] = true
      end
    end
  end
  return out
end

--- A segment (zone coordinates) cut into dashes DASH_PX long with gaps as long, in canvas pixels: { {x1, y1, x2, y2} }.
function Route.dashes(seg, w, h)
  local ax, ay, bx, by = seg[1] / 100 * w, seg[2] / 100 * h, seg[3] / 100 * w, seg[4] / 100 * h
  local len = math.sqrt((bx - ax) ^ 2 + (by - ay) ^ 2)
  local out, step = {}, Route.DASH_PX
  local at = 0
  while at < len do
    local e = math.min(len, at + step)
    out[#out + 1] = { ax + (bx - ax) * at / len, ay + (by - ay) * at / len, ax + (bx - ax) * e / len, ay + (by - ay) * e / len }
    at = at + 2 * step
  end
  return out
end

local function drawLines(map, stops, from)
  local canvas = map:GetCanvas()
  local w, h = canvas:GetWidth(), canvas:GetHeight()
  if w == 0 then return end
  local holder = lineLayer(map, canvas)
  if not holder.CreateLine then return end
  -- A coloured line on a black casing: it stands out on the map's yellow and tan. Dashes (a leg along an earlier one)
  -- sit above the plain lines, with a casing of their own.
  local n, nd = 0, 0
  local function pairOf(pool, i, sublevel)
    local pair = pool[i]
    if not pair then
      local casing = holder:CreateLine(nil, "ARTWORK", nil, sublevel)
      casing:SetColorTexture(0.04, 0.03, 0.02, 0.85)
      pair = { casing, holder:CreateLine(nil, "ARTWORK", nil, sublevel + 1) }
      pool[i] = pair
    end
    return pair
  end
  local function draw(pair, c, thick, x1, y1, x2, y2)
    pair[1]:SetThickness(thick + Route.CASING)
    pair[2]:SetThickness(thick)
    pair[2]:SetColorTexture(c[1], c[2], c[3], 1)
    for _, l in ipairs(pair) do
      l:SetStartPoint("TOPLEFT", canvas, x1, -y1)
      l:SetEndPoint("TOPLEFT", canvas, x2, -y2)
      l:Show()
    end
  end
  local legs = Route.legs(stops, from)
  local shared = Route.shared(legs, w, h)
  for li, leg in ipairs(legs) do
    local c = Route.COLORS[leg[1]]
    local thick = Route.THICKNESS[leg[1]] or Route.THICKNESS[#Route.THICKNESS]
    for si, seg in ipairs(leg[2]) do
      if shared[li] and shared[li][si] then
        for _, d in ipairs(Route.dashes(seg, w, h)) do
          nd = nd + 1
          draw(pairOf(dashes, nd, 3), c, thick, d[1], d[2], d[3], d[4])
        end
      else
        n = n + 1
        draw(pairOf(lines, n, 1), c, thick, seg[1] / 100 * w, seg[2] / 100 * h, seg[3] / 100 * w, seg[4] / 100 * h)
      end
    end
  end
end

local function makeProvider()
  local p = CreateFromMixins(MapCanvasDataProviderMixin)
  function p:RemoveAllData()
    self:GetMap():RemoveAllPinsByTemplate(TEMPLATE)
    hideLines()
  end
  function p:RefreshAllData()
    self:RemoveAllData()
    local r = Route.current()
    local map = self:GetMap()
    if not r then return end
    local id = map:GetMapID()
    if id == r.map then
      -- The route's zone: the stops drawn (one in a capital beyond the map's edge sits at the edge) and the way to each.
      drawLines(map, r.stops, (Route.progress()))
      for _, w in ipairs(Route.window()) do map:AcquirePin(TEMPLATE, w.stop, nil, nil, w.slot) end
    else
      -- A capital's own map (Orgrimmar from Durotar's route): those of them in it, where they really are.
      for _, w in ipairs(Route.window()) do
        local s = w.stop
        if s.cityMap == id and s.cx and s.cy then map:AcquirePin(TEMPLATE, s, s.cx, s.cy, w.slot) end
      end
    end
  end
  function p:OnMapChanged() self:RefreshAllData(); updateBar() end
  return p
end

-- The route bar on the world map (bottom left): which route is shown (click to pick another, the same entries as the
-- compass menu), < where you are >, and Clear. Shown while there is a route to pick.

--- What the bar shows: nil when there is no route to pick, else { title, step } (step nil when none is shown).
function Route.barState()
  if #Route.journals() == 0 then return nil end
  local pick = Route.selected() and find(Route.selected())
  if not (pick and Route.current()) then return { title = "Pick a route" } end
  return { title = pick.title, step = Route.stepText() }
end

local bar
local BAR_GOLD = { 0.89, 0.64, 0.10 }

local function barButton(text, tip, run)
  local b = CreateFrame("Button", nil, bar)
  b:SetHeight(22)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.label:SetPoint("CENTER", 0, 0)
  b.label:SetTextColor(BAR_GOLD[1], BAR_GOLD[2], BAR_GOLD[3])
  b:RegisterForClicks("LeftButtonUp")
  b:SetScript("OnClick", run)
  b:SetScript("OnEnter", function(self)
    self.label:SetTextColor(1, 1, 1)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(tip, 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self)
    self.label:SetTextColor(BAR_GOLD[1], BAR_GOLD[2], BAR_GOLD[3])
    GameTooltip:Hide()
  end)
  function b:SetLabel(t)
    self.label:SetText(t)
    self:SetWidth(math.max(18, (tonumber(self.label:GetStringWidth()) or 0) + 12))
  end
  b:SetLabel(text)
  return b
end

local function openPicker(self)
  if MenuUtil and MenuUtil.CreateContextMenu and ns.UI and ns.UI.FillRouteMenu then
    MenuUtil.CreateContextMenu(self, function(_, root) ns.UI.FillRouteMenu(root) end)
    return
  end
  -- No game menu: on to the next route (and from the last to none).
  local list, pick = Route.journals(), Route.selected()
  for i, j in ipairs(list) do
    if j.key == pick then
      if list[i + 1] then Route.show(list[i + 1].key) else Route.clear() end
      return
    end
  end
  if list[1] then Route.show(list[1].key) end
end

local function buildBar()
  local host = WorldMapFrame.ScrollContainer or WorldMapFrame
  bar = CreateFrame("Frame", "CrewlogRouteBar", host, "TooltipBackdropTemplate")
  bar:SetHeight(30)
  bar:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 8, 8)
  bar:EnableMouse(true)
  bar.pick = barButton("", "Pick the route to show", openPicker)
  bar.back = barButton("<", "Back to the stop before", function() Route.back() end)
  bar.step = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  bar.forward = barButton(">", "On to the next stop", function() Route.reached() end)
  bar.clear = barButton("Clear", "Take the route off the map", function() Route.clear() end)
end

updateBar = function()
  if not (WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown()) then
    if bar then bar:Hide() end
    return
  end
  local state = Route.barState()
  if not state then
    if bar then bar:Hide() end
    return
  end
  if not bar then buildBar() end
  bar:SetFrameLevel(Route.topLevel(WorldMapFrame) + 20)   -- above the map's pins and our lines
  bar.pick:SetLabel(MUTED .. "Route:|r " .. state.title)
  local x = 8
  local function place(w, width)
    w:ClearAllPoints()
    w:SetPoint("LEFT", bar, "LEFT", x, 0)
    w:Show()
    x = x + width + 4
  end
  place(bar.pick, tonumber(bar.pick:GetWidth()) or 80)
  local shown = state.step ~= nil
  for _, w in ipairs({ bar.back, bar.step, bar.forward, bar.clear }) do w:SetShown(shown) end
  if shown then
    local _, at = Route.progress()
    bar.back:SetAlpha(at > 1 and 1 or 0.35)
    bar.step:SetText(state.step)
    place(bar.back, 18)
    place(bar.step, tonumber(bar.step:GetStringWidth()) or 30)
    place(bar.forward, 18)
    place(bar.clear, tonumber(bar.clear:GetWidth()) or 40)
  end
  bar:SetWidth(x + 4)
  bar:Show()
end

function Route.Start(database)
  db = database
  db.ui.sortTracker = nil   -- 0.9.8 kept sorting as a setting; it's something you pick now
  if not (WorldMapFrame and WorldMapFrame.AddDataProvider and MapCanvasDataProviderMixin and CreateFromMixins) then return end
  provider = makeProvider()
  WorldMapFrame:AddDataProvider(provider)
  if WorldMapFrame.HookScript then
    WorldMapFrame:HookScript("OnShow", function() updateBar() end)
    WorldMapFrame:HookScript("OnHide", function() updateBar() end)
  end
end

--- Whether this game client can draw the route at all.
function Route.supported() return provider ~= nil end

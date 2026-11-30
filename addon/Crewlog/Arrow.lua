-- The arrow to the route's next stop (Route.lua): a small frame on screen that turns toward the stop as you move and
-- turn, with its number, place, how far along the route and distance. Reaching the stop moves it on to the next; the < and > on that line step back
-- and forth through the stops. Drag the arrow to move it. Shown while a route is picked and "Arrow to the next stop" is on
-- (compass menu). Reaching a stop moves the route on with the arrow off too.
local ADDON, ns = ...
local U = ns.U
local Arrow = {}
ns.Arrow = Arrow

local GOLD, MUTED, WHITE = U.C.GOLD, U.C.MUTED, U.C.WHITE
Arrow.REACHED_YARDS = 30       -- this close counts as there
Arrow.REACHED_MAP = 0.8        -- ... in zone coordinates (0-100), when the game can't tell yards
local EVERY = 0.1              -- seconds between updates
Arrow.FOLLOW_EVERY = 0.5       -- seconds between checks for a reached stop while the arrow isn't shown
local db, frame, showTip

function Arrow.on() return db ~= nil and db.ui.arrow ~= false end

function Arrow.setOn(on)
  if on then db.ui.arrow = nil else db.ui.arrow = false end
  U.say(on and "arrow to the next stop on." or "arrow to the next stop off: the route still moves on as you reach its stops.")
  Arrow.update()
end

local function xy(v)
  if not v then return nil end
  if v.GetXY then return v:GetXY() end
  return v.x, v.y
end

--- From (px, py) to (tx, ty), zone coordinates (0-100) on uiMap: distance in yards (nil when the game can't tell),
--- the direction as an angle counter-clockwise from north (as GetPlayerFacing counts), and the distance on the map.
function Arrow.heading(uiMap, px, py, tx, ty)
  local mapDist = math.sqrt((tx - px) ^ 2 + (ty - py) ^ 2)
  local toWorld = C_Map and C_Map.GetWorldPosFromMapPos
  if toWorld and CreateVector2D then
    local _, a = toWorld(uiMap, CreateVector2D(px / 100, py / 100))
    local _, b = toWorld(uiMap, CreateVector2D(tx / 100, ty / 100))
    local ax, ay = xy(a)
    local bx, by = xy(b)
    if ax and bx then
      -- World coordinates: x grows to the north, y to the west.
      local dn, dw = bx - ax, by - ay
      return math.sqrt(dn * dn + dw * dw), math.atan2(dw, dn), mapDist
    end
  end
  -- On the map north is up and y grows downwards.
  return nil, math.atan2(-(tx - px), -(ty - py)), mapDist
end

--- Where the player and the stop are, on a map both are on: uiMap, px, py, tx, ty (zone coordinates); nil when the
--- player is elsewhere.
function Arrow.positions(route, stop)
  local get = C_Map and C_Map.GetPlayerMapPosition
  if not get then return nil end
  local p = get(route.map, "player")
  local px, py = xy(p)
  if px and px > 0 then return route.map, px * 100, py * 100, stop.x, stop.y end
  if stop.cityMap and stop.cx then
    p = get(stop.cityMap, "player")
    px, py = xy(p)
    if px and px > 0 then return stop.cityMap, px * 100, py * 100, stop.cx, stop.cy end
  end
end

local function isReached(dist, mapDist)
  return (dist and dist <= Arrow.REACHED_YARDS) or (not dist and mapDist <= Arrow.REACHED_MAP)
end

--- Moves the route on when its next stop is reached, whether the arrow is shown or not. True when it moved on.
function Arrow.follow()
  local Route = ns.Route
  local route, stop = Route.current(), Route.target()
  if not (route and stop) then return false end
  local map, px, py, tx, ty = Arrow.positions(route, stop)
  if not map then return false end
  local dist, _, mapDist = Arrow.heading(map, px, py, tx, ty)
  if not isReached(dist, mapDist) then return false end
  Route.reached()
  return true
end

local function yards(d)
  if d >= 1000 then return string.format("%.1fk yd", d / 1000) end
  return string.format("%d yd", math.floor(d + 0.5))
end

--- One update: turn the arrow, show the distance, and move on when the stop is reached. Returns what it showed
--- ("here", "far", "off" or nil) for the tests.
function Arrow.tick()
  local Route = ns.Route
  local route = Route.current()
  local stop, at = Route.target()
  if not (frame and route and stop and Arrow.on()) then return nil end
  local from = Route.progress()
  local c = Route.COLORS[at - from + 1] or Route.COLORS[1]
  frame.title:SetText(GOLD .. stop.n .. ".|r " .. (stop.place or ""))
  if frame.back then frame.back:SetAlpha(at > 1 and 1 or 0.35) end
  if frame.tipStop ~= stop and GameTooltip.IsOwned and GameTooltip:IsOwned(frame) then showTip(frame) end   -- follows the arrow on
  local step = WHITE .. (Route.stepText() or "") .. " · |r"
  local map, px, py, tx, ty = Arrow.positions(route, stop)
  if not map then
    frame.arrow:Hide()
    frame.arrowGrip:Hide()
    frame.dist:SetText(step .. "in " .. (route.zone or "another zone"))
    frame.fit()
    return "off"
  end
  local dist, angle, mapDist = Arrow.heading(map, px, py, tx, ty)
  if isReached(dist, mapDist) then
    Route.reached()
    return "here"
  end
  local facing = GetPlayerFacing and GetPlayerFacing()
  if facing then
    frame.arrow:SetVertexColor(c[1], c[2], c[3])
    frame.arrow:SetRotation(angle - facing)
    frame.arrow:Show()
    frame.arrowGrip:Show()
  else
    frame.arrow:Hide()   -- the game hides your facing (instances)
    frame.arrowGrip:Hide()
  end
  frame.dist:SetText(step .. (dist and yards(dist) or string.format("%.0f%% of the map", mapDist)))
  frame.fit()
  return "far"
end

local function savePosition()
  local point, _, rel, x, y = frame:GetPoint(1)
  if point then db.ui.arrowPos = { point, rel, x, y } end
end

-- A "<" or ">" at either end of the "2 of 7 · 900 yd" line (beside the arrow they'd be in the way of its turning): a
-- round button, a gold ring around a dark disc like the route's stops on the map, so it stands out on light ground too.
local SIZE = 22
local function disc(b, layer, inset, r, g, bl, a)
  local t = b:CreateTexture(nil, layer)
  t:SetPoint("TOPLEFT", inset, -inset)
  t:SetPoint("BOTTOMRIGHT", -inset, inset)
  t:SetColorTexture(r, g, bl, a)
  if b.CreateMaskTexture then
    local mask = b:CreateMaskTexture()
    mask:SetAllPoints(t)
    mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    t:AddMaskTexture(mask)
  end
  return t
end

local function stepButton(text, point, x, run, tip)
  local b = CreateFrame("Button", nil, frame)
  b:SetSize(SIZE, SIZE)
  b:SetPoint(point, frame.dist, point == "RIGHT" and "LEFT" or "RIGHT", x, 0)
  b.ring = disc(b, "BACKGROUND", 0, 0.89, 0.64, 0.10, 1)
  b.face = disc(b, "ARTWORK", 2, 0.09, 0.15, 0.19, 0.95)
  local nudge = text == "<" and -1 or 1   -- the chevron looks centred a pixel towards its point
  local label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("CENTER", nudge, 0)
  label:SetText(text)
  local function look(hover)
    if hover then
      b.face:SetColorTexture(0.16, 0.27, 0.33, 0.95)
      label:SetTextColor(1, 1, 1)
    else
      b.face:SetColorTexture(0.09, 0.15, 0.19, 0.95)
      label:SetTextColor(0.89, 0.64, 0.10)
    end
  end
  b:RegisterForClicks("LeftButtonUp")
  b:SetScript("OnClick", run)
  b:SetScript("OnMouseDown", function() label:SetPoint("CENTER", nudge + 1, -1) end)
  b:SetScript("OnMouseUp", function() label:SetPoint("CENTER", nudge, 0) end)
  b:SetScript("OnEnter", function(self)
    look(true)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(tip, 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function()
    look(false)
    GameTooltip:Hide()
  end)
  look(false)
  return b
end

showTip = function(self)
  local stop = ns.Route.target()
  if not stop then return end
  self.tipStop = stop
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
  GameTooltip:AddLine(GOLD .. stop.n .. ".|r " .. (stop.place or ""), 1, 1, 1)
  for _, t in ipairs(stop.tasks or {}) do GameTooltip:AddLine(t, 0.9, 0.93, 0.92, true) end
  GameTooltip:AddLine(MUTED .. "Drag to move · < and > step through the stops|r", 1, 1, 1, true)
  GameTooltip:Show()
end

-- Only the arrow, its title and the < > take the mouse: clicks and camera drags on the empty space around them reach
-- the world.
local function grip(region)
  local g = CreateFrame("Frame", nil, frame)
  g:SetAllPoints(region)
  g:EnableMouse(true)
  g:RegisterForDrag("LeftButton")
  g:SetScript("OnDragStart", function() frame:StartMoving() end)
  g:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); savePosition() end)
  g:SetScript("OnEnter", function() showTip(frame) end)
  g:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return g
end

local function build()
  frame = CreateFrame("Frame", "CrewlogArrowFrame", UIParent)
  frame:SetSize(120, 84)
  frame:SetFrameStrata("MEDIUM")
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  frame:EnableMouse(false)
  local pos = db.ui.arrowPos
  if type(pos) == "table" and pos[1] then
    frame:SetPoint(pos[1], UIParent, pos[2] or pos[1], tonumber(pos[3]) or 0, tonumber(pos[4]) or 0)
  else
    frame:SetPoint("TOP", UIParent, "TOP", 0, -140)
  end
  frame.arrow = frame:CreateTexture(nil, "ARTWORK")
  frame.arrow:SetTexture("Interface\\AddOns\\Crewlog\\media\\arrow")   -- white with a dark edge, tinted per stop
  frame.arrow:SetSize(44, 44)
  frame.arrow:SetPoint("TOP", 0, 0)
  frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.title:SetPoint("TOP", frame.arrow, "BOTTOM", 0, 0)
  frame.dist = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.dist:SetPoint("TOP", frame.title, "BOTTOM", 0, -6)
  -- A faint dark band behind the two lines of text, so they read over bright ground and snow.
  frame.shade = frame:CreateTexture(nil, "BACKGROUND")
  frame.shade:SetColorTexture(0, 0, 0, 0.45)
  frame.shade:SetPoint("TOP", frame.title, "TOP", 0, 3)
  frame.shade:SetPoint("BOTTOM", frame.dist, "BOTTOM", 0, -3)
  frame.fit = function()
    local w = math.max(tonumber(frame.title:GetStringWidth()) or 0, tonumber(frame.dist:GetStringWidth()) or 0)
    frame.shade:SetWidth(w + 12)
  end
  frame.back = stepButton("<", "RIGHT", -12, function() ns.Route.back() end, "Back to the stop before")
  frame.forward = stepButton(">", "LEFT", 12, function() ns.Route.reached() end, "On to the next stop")
  frame.close = stepButton("×", "LEFT", 12 + SIZE + 6, function() Arrow.setOn(false) end,
    "Hide the arrow. Route on map → Arrow to the next stop brings it back.")
  frame.arrowGrip = grip(frame.arrow)
  grip(frame.title)
  local wait = 0
  frame:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - (elapsed or 0)
    if wait > 0 then return end
    wait = EVERY
    Arrow.tick()
  end)
  frame:Hide()
end

--- Shows or hides the arrow for the route and setting as they are now.
function Arrow.update()
  if not db then return end
  local show = Arrow.on() and ns.Route.target() ~= nil
  if show and not frame then build() end
  if not frame then return end
  if show then
    frame:Show()
    Arrow.tick()
  else
    frame:Hide()
  end
end

function Arrow.Start(database)
  db = database
  Arrow.update()
  -- With the arrow off (or hidden), still move the route on as its stops are reached.
  local watcher, wait = CreateFrame("Frame"), 0
  watcher:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - (elapsed or 0)
    if wait > 0 then return end
    wait = Arrow.FOLLOW_EVERY
    if frame and frame:IsShown() then return end   -- the arrow's own updates do it
    Arrow.follow()
  end)
end

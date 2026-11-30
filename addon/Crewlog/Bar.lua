-- The Crewlog hotbar (off until turned on: compass menu → Hotbar, or /cl bar): Sync now, then three buttons the player
-- fills from a list of actions (right-click one to choose). Drag it anywhere; it remembers where and what.
local _, ns = ...
local U = ns.U
local Bar = {}
ns.Bar = Bar

local GOLD, MUTED = U.C.GOLD, U.C.MUTED
local ICON = "Interface\\AddOns\\Crewlog\\media\\minimap"
local W, H, GAP = 48, 24, 3
local SLOTS = 3
local db, frame

local function guid() return ns.Collector.guid() end
local function toggle(get, set) return { isOn = get, run = function() set(not get()) end } end
local function with(t, extra) for k, v in pairs(extra) do t[k] = v end return t end

-- What a slot can do. `short` fits on the button; `text` is the name in the chooser and the tooltip.
Bar.ACTIONS = {
  { id = "crew", short = "Crew", text = "Crew window", hint = "Your journal crew, and crewmates in your group, live",
    run = function() ns.Crew.Toggle(guid(), "crew") end },
  { id = "next", short = "Next up", text = "Next up", hint = "What to pick up next where you are",
    run = function() ns.Crew.Toggle(guid(), "next") end },
  { id = "nextstop", short = "Stop >", text = "Next stop", hint = "The route moves on to its next stop",
    run = function() ns.Route.reached() end },
  { id = "prevstop", short = "< Stop", text = "Previous stop", hint = "Back to the route's stop before",
    run = function() ns.Route.back() end },
  with({ id = "arrow", short = "Arrow", text = "Arrow to the next stop", hint = "Shows or hides the arrow" },
    toggle(function() return ns.Arrow.on() end, function(on) ns.Arrow.setOn(on) end)),
  with({ id = "tips", short = "Tips", text = "Crew on quest tooltips", hint = "Who in your crew has a quest, on its tooltip" },
    toggle(function() return ns.Tooltips.on() end, function(on) ns.Tooltips.setOn(on) end)),
  with({ id = "quiet", short = "Quiet", text = "Only tell me when something needs me", hint = "Less chat at vendors and quest givers" },
    toggle(function() return ns.UI.quietOn() end, function(on) ns.UI.setQuiet(on) end)),
  with({ id = "junk", short = "Junk", text = "Sell grey items", hint = "As you open a vendor" },
    toggle(function() return ns.Vendor.junkOn() end, function(on) ns.Vendor.setJunk(on) end)),
  with({ id = "repair", short = "Repair", text = "Repair with your gold", hint = "As you open a vendor" },
    toggle(function() return ns.Vendor.repairOn() end, function(on) ns.Vendor.setRepair(on) end)),
  with({ id = "accept", short = "Accept", text = "Accept quests", hint = "As you talk to a quest giver" },
    toggle(function() return ns.Givers.acceptOn() end, function(on) ns.Givers.setAccept(on) end)),
  with({ id = "turnin", short = "Turn in", text = "Turn in quests", hint = "As you talk to a quest giver" },
    toggle(function() return ns.Givers.turnInOn() end, function(on) ns.Givers.setTurnIn(on) end)),
  { id = "menu", short = "Menu", text = "The Crewlog menu", hint = "Everything else, as on the compass",
    run = function(button) ns.UI.Menu(button) end },
}
Bar.DEFAULT = { "crew", "next", "nextstop" }

function Bar.action(id)
  for _, a in ipairs(Bar.ACTIONS) do if a.id == id then return a end end
end

function Bar.on() return db ~= nil and db.ui.bar == true end

--- What slot i (1–3) holds: the player's choice, else the default.
function Bar.slot(i)
  local id = db and db.ui.barSlots and db.ui.barSlots[i]
  return Bar.action(id) or Bar.action(Bar.DEFAULT[i])
end

function Bar.setSlot(i, id)
  if not Bar.action(id) then return end
  db.ui.barSlots = db.ui.barSlots or {}
  for k = 1, SLOTS do db.ui.barSlots[k] = db.ui.barSlots[k] or Bar.DEFAULT[k] end
  db.ui.barSlots[i] = id
  Bar.refresh()
end

-- Looks ----------------------------------------------------------------------------------------

local function look(b, hover)
  local a = b.action
  local lit = a and a.isOn and a.isOn()
  b.face:SetColorTexture(hover and 0.16 or 0.09, hover and 0.27 or 0.15, hover and 0.33 or 0.19, 0.95)
  b.edge:SetColorTexture(0.89, 0.64, 0.10, (lit or b.sync) and 1 or 0.55)
  if b.label then
    if lit or hover then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(0.89, 0.64, 0.10) end
  end
end

function Bar.refresh()
  if not frame then return end
  for i = 1, SLOTS do
    local b = frame.slots[i]
    b.action = Bar.slot(i)
    b.label:SetText(b.action.short)
    look(b, b.hover)
  end
  look(frame.sync, frame.sync.hover)
end

-- Chooser: the game's own menu where there is one, else each right-click moves on to the next action.
local function choose(b)
  local i = b.index
  if MenuUtil and MenuUtil.CreateContextMenu then
    MenuUtil.CreateContextMenu(b, function(_, root)
      root:CreateTitle("Button " .. (i + 1) .. " does")
      for _, a in ipairs(Bar.ACTIONS) do
        root:CreateRadio(a.text, function() return Bar.slot(i).id == a.id end, function() Bar.setSlot(i, a.id) end)
      end
    end)
    return
  end
  local at = 1
  for k, a in ipairs(Bar.ACTIONS) do if a.id == Bar.slot(i).id then at = k end end
  local nextAction = Bar.ACTIONS[at % #Bar.ACTIONS + 1]
  Bar.setSlot(i, nextAction.id)
  U.say("button " .. (i + 1) .. ": " .. nextAction.text .. " (right-click again for the next one).")
end

local function tip(b)
  GameTooltip:SetOwner(b, "ANCHOR_TOP")
  if b.sync then
    GameTooltip:AddLine(GOLD .. "Sync now|r", 1, 1, 1)
    GameTooltip:AddLine("Reloads your UI for a moment, so the Crewlog app can pick up your progress", 0.9, 0.93, 0.92, true)
    GameTooltip:AddLine(MUTED .. "Right-click: the Crewlog menu · drag to move|r", 1, 1, 1, true)
  else
    local a = b.action
    GameTooltip:AddLine(GOLD .. a.text .. "|r" .. (a.isOn and (a.isOn() and "  on" or "  off") or ""), 1, 1, 1)
    if a.hint then GameTooltip:AddLine(a.hint, 0.9, 0.93, 0.92, true) end
    GameTooltip:AddLine(MUTED .. "Right-click to choose what this button does · drag to move|r", 1, 1, 1, true)
  end
  GameTooltip:Show()
end

local function button(x, sync)
  local b = CreateFrame("Button", nil, frame)
  b:SetSize(sync and H or W, H)
  b:SetPoint("LEFT", frame, "LEFT", x, 0)
  b.sync, b.hover, b.action, b.label = sync, false, false, false
  b.edge = b:CreateTexture(nil, "BACKGROUND")
  b.edge:SetAllPoints()
  b.face = b:CreateTexture(nil, "BORDER")
  b.face:SetPoint("TOPLEFT", 1, -1)
  b.face:SetPoint("BOTTOMRIGHT", -1, 1)
  if sync then
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 2, -2)
    icon:SetPoint("BOTTOMRIGHT", -2, 2)
    icon:SetTexture(ICON)
  else
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    b.label:SetPoint("CENTER")
  end
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function() frame:StartMoving() end)
  b:SetScript("OnDragStop", function()
    frame:StopMovingOrSizing()
    local point, _, rel, px, py = frame:GetPoint()
    db.ui.barPos = { point, rel, px, py }
  end)
  b:SetScript("OnEnter", function(self) self.hover = true; look(self, true); tip(self) end)
  b:SetScript("OnLeave", function(self) self.hover = false; look(self, false); GameTooltip:Hide() end)
  return b
end

local function build()
  frame = CreateFrame("Frame", "CrewlogHotbar", UIParent)
  frame:SetSize(H + SLOTS * (W + GAP) + GAP, H)
  frame:SetMovable(true)
  frame:SetClampedToScreen(true)
  frame:SetFrameStrata("MEDIUM")
  local pos = db.ui.barPos
  if type(pos) == "table" and pos[1] then
    frame:SetPoint(pos[1], UIParent, pos[2] or pos[1], tonumber(pos[3]) or 0, tonumber(pos[4]) or 0)
  else
    frame:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 150)
  end
  frame.sync = button(0, true)
  frame.sync:SetScript("OnClick", function(self, mouse)
    if mouse == "RightButton" then ns.UI.Menu(self) return end
    ns.UI.Sync(true)
  end)
  frame.slots = {}
  for i = 1, SLOTS do
    local b = button(H + GAP + (i - 1) * (W + GAP), false)
    b.index = i
    b:SetScript("OnClick", function(self, mouse)
      if mouse == "RightButton" then choose(self) return end
      self.action.run(self)
      look(self, self.hover)
      if self.hover then tip(self) end
    end)
    frame.slots[i] = b
  end
  -- On/off buttons follow the setting, also when it changes from the menu or a /cl command.
  local wait = 0
  frame:SetScript("OnUpdate", function(_, elapsed)
    wait = wait - (elapsed or 0)
    if wait > 0 then return end
    wait = 0.5
    Bar.refresh()
  end)
  Bar.refresh()
end

function Bar.update()
  if not db then return end
  if Bar.on() and not frame then build() end
  if not frame then return end
  if Bar.on() then frame:Show() else frame:Hide() end
end

function Bar.setOn(on)
  db.ui.bar = on or nil
  Bar.update()
  U.say(on and "hotbar on: Sync now and three buttons you choose (right-click one). Drag it anywhere."
    or "hotbar off (/cl bar brings it back).")
end

function Bar.Start(theDb)
  db = theDb
  Bar.update()
end

--- For tests: the bar's frame, once built.
function Bar.frame() return frame end

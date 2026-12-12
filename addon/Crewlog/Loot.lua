-- Safer loot rolls (opt-in, off to start): Crewlog's own roll window in place of the game's Need/Greed/Pass windows.
-- One row per item up for a roll, with big Greed and Pass buttons and a small Need button that only rolls Need while
-- Shift is held, so a slip of the mouse never rolls Need. It rolls with the game's RollOnLoot; the game's own windows
-- for those rolls are hidden while it's on. (Bind-on-pickup still asks the game's own "are you sure".)
local _, ns = ...
local U = ns.U
local Loot = {}
ns.Loot = Loot

local say = U.say
local db
local NEED, GREED, PASS = 1, 2, 0
local ROW_H, MAX_ROWS = 46, 8

local win
local rows = {}      -- shown rows, in the order the rolls came
local pool = {}      -- row frames to reuse

function Loot.on() return db ~= nil and db.ui.safeRolls == true end

--- The game's roll windows that exist now.
function Loot.frames()
  local out = {}
  for i = 1, tonumber(rawget(_G, "NUM_GROUP_LOOT_FRAMES")) or 4 do
    local f = rawget(_G, "GroupLootFrame" .. i)
    if f then out[#out + 1] = f end
  end
  return out
end

local function canRoll()
  return rawget(_G, "RollOnLoot") ~= nil and rawget(_G, "GetLootRollItemInfo") ~= nil
end

local function find(rollID)
  for i, r in ipairs(rows) do if r.rollID == rollID then return r, i end end
end

-- The game's window for a roll we show: hidden (ours does it). Only while ours is on and can roll.
local function hideTheirs()
  if not (Loot.on() and canRoll()) then return end
  for _, f in ipairs(Loot.frames()) do
    if f.rollID and find(f.rollID) and f.Hide and (not f.IsShown or f:IsShown()) then f:Hide() end
  end
end

local function layout()
  if not win then return end
  for i, r in ipairs(rows) do
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -26 - (i - 1) * ROW_H)
    r:SetPoint("TOPRIGHT", win, "TOPRIGHT", -10, -26 - (i - 1) * ROW_H)
  end
  win:SetHeight(34 + math.max(1, #rows) * ROW_H)
  win:SetShown(#rows > 0)
end

local function drop(rollID)
  local r, i = find(rollID)
  if not r then return end
  table.remove(rows, i)
  r:Hide()
  r.rollID = nil
  pool[#pool + 1] = r
  layout()
end
Loot.drop = drop

local function roll(r, kind)
  if not r.rollID then return end
  if kind == NEED then
    if not r.canNeed then return end
    if not (IsShiftKeyDown and IsShiftKeyDown()) then
      say("hold Shift and click Need to roll Need (safer loot rolls are on: /cl loot).")
      return
    end
  elseif kind == GREED and not r.canGreed then
    return
  end
  local id = r.rollID
  RollOnLoot(id, kind)
  drop(id)
end

local function button(parent, label, w, h, large)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, h)
  b:SetText(label)
  if large and b.GetFontString and b:GetFontString() and GameFontNormalLarge then b:GetFontString():SetFontObject(GameFontNormalLarge) end
  return b
end

local function newRow()
  local r = CreateFrame("Frame", nil, win)
  r:SetHeight(ROW_H - 4)
  local icon = CreateFrame("Button", nil, r)
  icon:SetSize(36, 36)
  icon:SetPoint("LEFT", r, "LEFT", 0, 0)
  icon.tex = icon:CreateTexture(nil, "ARTWORK")
  icon.tex:SetAllPoints()
  icon:SetScript("OnEnter", function(self)
    if r.rollID and GameTooltip and GameTooltip.SetLootRollItem then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetLootRollItem(r.rollID)
      GameTooltip:Show()
    end
  end)
  icon:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  icon:SetScript("OnClick", function()
    local link = r.rollID and rawget(_G, "GetLootRollItemLink") and GetLootRollItemLink(r.rollID)
    if link and IsShiftKeyDown and IsShiftKeyDown() and rawget(_G, "ChatEdit_InsertLink") then ChatEdit_InsertLink(link) end
  end)
  r.icon = icon

  r.pass = button(r, "Pass", 84, 30, true)
  r.pass:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.greed = button(r, "Greed", 84, 30, true)
  r.greed:SetPoint("RIGHT", r.pass, "LEFT", -6, 0)
  r.need = button(r, "Need", 52, 22, false)
  r.need:SetPoint("RIGHT", r.greed, "LEFT", -10, 0)
  r.need:SetAlpha(0.6)
  r.pass:SetScript("OnClick", function() roll(r, PASS) end)
  r.greed:SetScript("OnClick", function() roll(r, GREED) end)
  r.need:SetScript("OnClick", function() roll(r, NEED) end)
  r.need:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Hold Shift to roll Need", 1, 0.82, 0, true)
    GameTooltip:Show()
  end)
  r.need:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

  r.name = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  r.name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
  r.name:SetPoint("RIGHT", r.need, "LEFT", -8, 0)
  r.name:SetJustifyH("LEFT")
  r.bind = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.bind:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)

  r.timer = CreateFrame("StatusBar", nil, r)
  r.timer:SetPoint("BOTTOMLEFT", icon, "BOTTOMRIGHT", 8, 0)
  r.timer:SetPoint("RIGHT", r.need, "LEFT", -8, 0)
  r.timer:SetHeight(5)
  r.timer:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
  r.timer:SetStatusBarColor(1, 0.82, 0)
  r.timer:SetMinMaxValues(0, 1)
  return r
end

local function enable(b, on) if on then b:Enable() else b:Disable() end end

local function fill(r, rollID, rollTime)
  local texture, name, count, quality, bop, canNeed, canGreed = GetLootRollItemInfo(rollID)
  r.rollID, r.total = rollID, tonumber(rollTime) or r.total or 60000
  r.canNeed, r.canGreed = canNeed ~= false, canGreed ~= false
  r.icon.tex:SetTexture(texture)
  local color = quality and rawget(_G, "ITEM_QUALITY_COLORS") and ITEM_QUALITY_COLORS[quality]
  local label = (name or "?") .. ((tonumber(count) or 1) > 1 and (" x" .. count) or "")
  r.name:SetText(color and color.hex and (color.hex .. label .. "|r") or label)
  r.bind:SetText(bop and "Bind on pickup" or "")
  enable(r.need, r.canNeed)
  enable(r.greed, r.canGreed)
  r:Show()
end

local function tick()
  if not win then return end
  local left = rawget(_G, "GetLootRollTimeLeft")
  for _, r in ipairs(rows) do
    if r.rollID and left then
      local ms = tonumber(left(r.rollID)) or 0
      r.timer:SetValue(math.max(0, math.min(1, ms / (r.total > 0 and r.total or 60000))))
    end
  end
end

local function build()
  win = CreateFrame("Frame", "CrewlogRollFrame", UIParent, "TooltipBackdropTemplate")
  win:SetWidth(400)
  local pos = db.ui.rollPos
  if type(pos) == "table" and pos[1] then
    win:SetPoint(pos[1], UIParent, pos[2] or pos[1], tonumber(pos[3]) or 0, tonumber(pos[4]) or 0)
  else
    win:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 260)
  end
  win:SetFrameStrata("DIALOG")
  win:SetMovable(true)
  win:SetClampedToScreen(true)
  win:EnableMouse(true)
  win:RegisterForDrag("LeftButton")
  win:SetScript("OnDragStart", win.StartMoving)
  win:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint(1)
    if type(point) == "string" then db.ui.rollPos = { point, rel, x, y } end
  end)
  win:SetScript("OnUpdate", tick)
  local title = win:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -8)
  title:SetText("Crewlog · Loot rolls  |cff999999(drag to move)|r")
  win:Hide()
end

local function open(rollID, rollTime)
  if not (Loot.on() and canRoll()) or not rollID then return end
  if not win then build() end
  local r = find(rollID)
  if not r then
    if #rows >= MAX_ROWS then return end
    r = table.remove(pool) or newRow()
    rows[#rows + 1] = r
  end
  fill(r, rollID, rollTime)
  layout()
  hideTheirs()
end
Loot.open = open

--- The row showing a roll (tests and the menu look at it).
function Loot.row(rollID) return (find(rollID)) end

function Loot.setOn(on)
  db.ui.safeRolls = on or nil
  say(on and "safer loot rolls: Crewlog's own roll window, with big Greed and Pass buttons, and Need only with Shift held."
    or "loot rolls are the game's own again.")
  if not on then
    -- Rolls still open go back to the game's windows.
    for i = #rows, 1, -1 do
      local id = rows[i].rollID
      drop(id)
      for _, f in ipairs(Loot.frames()) do if f.rollID == id and f.Show then f:Show() end end
    end
  end
end

function Loot.Start(database)
  db = database
  local f = CreateFrame("Frame")
  f:RegisterEvent("START_LOOT_ROLL")
  f:RegisterEvent("CANCEL_LOOT_ROLL")
  f:SetScript("OnEvent", function(_, ev, rollID, rollTime)
    if ev == "CANCEL_LOOT_ROLL" then drop(rollID) return end
    open(rollID, rollTime)
    -- The game opens its own window as it handles the same event: hide it a moment later too.
    if Loot.on() and C_Timer and C_Timer.After then C_Timer.After(0, hideTheirs) end
  end)
  if rawget(_G, "GroupLootFrame_OpenNewFrame") and hooksecurefunc then
    hooksecurefunc("GroupLootFrame_OpenNewFrame", hideTheirs)
  end
end

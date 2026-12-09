-- Safer loot rolls (opt-in, off to start): under each of the game's Need/Greed/Pass windows, two large buttons,
-- Greed and Pass, that press the game's own buttons; the game's small Need button is dimmed and only rolls Need
-- while Shift is held, so a slip of the mouse never rolls Need.
local _, ns = ...
local U = ns.U
local Loot = {}
ns.Loot = Loot

local say = U.say
local db
local dressed = {}   -- roll window -> our strip

function Loot.on() return db ~= nil and db.ui.safeRolls == true end

-- The game's buttons on a roll window (named children in older clients, parentKeys in newer ones).
local function button(frame, key)
  local name = frame.GetName and frame:GetName()
  return frame[key] or (name and rawget(_G, name .. key))
end
Loot.button = button

local function refresh(frame)
  local strip = dressed[frame]
  if not strip then return end
  local on = Loot.on()
  strip:SetShown(on)
  local need = button(frame, "NeedButton")
  if need then need:SetAlpha(on and 0.45 or 1) end
  if not on then return end
  for key, ours in pairs(strip.buttons) do
    local theirs = button(frame, key)
    local can = theirs ~= nil and (not theirs.IsEnabled or theirs:IsEnabled())
    if can then ours:Enable() else ours:Disable() end
  end
end

local function bigButton(strip, label, key, frame, anchor)
  local b = CreateFrame("Button", nil, strip, "UIPanelButtonTemplate")
  b:SetHeight(30)
  b:SetText(label)
  if b.GetFontString and b:GetFontString() and GameFontNormalLarge then b:GetFontString():SetFontObject(GameFontNormalLarge) end
  if anchor then b:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 8, 0) else b:SetPoint("TOPLEFT", strip, "TOPLEFT", 0, 0) end
  b:SetScript("OnClick", function()
    local theirs = button(frame, key)
    if theirs and theirs.Click and (not theirs.IsEnabled or theirs:IsEnabled()) then theirs:Click() end
  end)
  return b
end

-- Need only with Shift held (when safer rolls are on); without it, a line in chat says how.
local function guardNeed(frame)
  local need = button(frame, "NeedButton")
  if not (need and need.GetScript and need.SetScript) then return end
  local orig = need:GetScript("OnClick")
  if not orig then return end
  need:SetScript("OnClick", function(self, ...)
    if Loot.on() and not (IsShiftKeyDown and IsShiftKeyDown()) then
      say("hold Shift and click Need to roll Need (safer loot rolls are on: /cl loot).")
      return
    end
    return orig(self, ...)
  end)
  if need.HookScript and GameTooltip then
    need:HookScript("OnEnter", function()
      if Loot.on() then GameTooltip:AddLine("Crewlog: hold Shift to roll Need", 1, 0.82, 0, true); GameTooltip:Show() end
    end)
  end
end

local function dress(frame)
  if not frame or dressed[frame] then return end
  local strip = CreateFrame("Frame", nil, frame)
  strip:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 6, -2)
  strip:SetPoint("TOPRIGHT", frame, "BOTTOMRIGHT", -6, -2)
  strip:SetHeight(30)
  local greed = bigButton(strip, "Greed", "GreedButton", frame, nil)
  local pass = bigButton(strip, "Pass", "PassButton", frame, greed)
  local function size()
    local w = (strip.GetWidth and strip:GetWidth()) or 0
    if w > 0 then greed:SetWidth((w - 8) / 2); pass:SetWidth((w - 8) / 2) end
  end
  strip:SetScript("OnSizeChanged", size)
  greed:SetWidth(120); pass:SetWidth(120)
  strip.buttons = { GreedButton = greed, PassButton = pass }
  dressed[frame] = strip
  guardNeed(frame)
  if frame.HookScript then frame:HookScript("OnShow", function() refresh(frame) end) end
  refresh(frame)
end

--- The game's roll windows that exist now.
function Loot.frames()
  local out = {}
  for i = 1, tonumber(rawget(_G, "NUM_GROUP_LOOT_FRAMES")) or 4 do
    local f = rawget(_G, "GroupLootFrame" .. i)
    if f then out[#out + 1] = f end
  end
  return out
end

local function dressAll()
  for _, f in ipairs(Loot.frames()) do dress(f) end
  for f in pairs(dressed) do refresh(f) end
end
Loot.refresh = dressAll
function Loot.strip(frame) return dressed[frame] end

function Loot.setOn(on)
  db.ui.safeRolls = on or nil
  say(on and "safer loot rolls: big Greed and Pass buttons under each roll, and Need only with Shift held."
    or "loot rolls are the game's own again.")
  dressAll()
end

function Loot.Start(database)
  db = database
  local f = CreateFrame("Frame")
  f:RegisterEvent("START_LOOT_ROLL")
  f:SetScript("OnEvent", function()
    if not Loot.on() then return end
    -- The game fills the window (and enables its buttons) as it opens it: look a moment later.
    dressAll()
    if C_Timer and C_Timer.After then C_Timer.After(0, dressAll) end
  end)
  if rawget(_G, "GroupLootFrame_OpenNewFrame") and hooksecurefunc then
    hooksecurefunc("GroupLootFrame_OpenNewFrame", function() if Loot.on() then dressAll() end end)
  end
  if Loot.on() then dressAll() end
end

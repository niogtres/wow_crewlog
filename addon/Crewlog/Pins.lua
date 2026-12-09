-- Bag pins (opt-in, off to start): Alt-click an item in your bags to pin it to its slot. The game's Clean Up Bags
-- sorts as usual, and right after it Crewlog moves every pinned item back to the slot it was pinned to. Alt-click
-- it again to unpin. Pins are kept per character: "this item lives in this slot".
local _, ns = ...
local U = ns.U
local Pins = {}
ns.Pins = Pins

local say = U.say
local db, guidOf
local MAX_MOVES = 60   -- one Clean Up never needs more; a guard against items that won't move
local STEP = 0.2       -- seconds between moves: the game locks both slots until the server answers
local SETTLE = 0.6     -- quiet time after the sort's last bag update before putting things back

local dressed = {}     -- item button -> its pin mark
local pending          -- a token while a sort is settling
local run              -- { moves, back } while putting things back
local owed             -- a sort finished during combat: put things back once it ends

local function routine(msg) if not (db and db.ui.quiet) then say(msg) end end

function Pins.on() return db ~= nil and db.ui.bagPins == true end

--- This character's pins: { ["bag:slot"] = itemID }.
function Pins.list()
  db.pins = db.pins or {}
  local g = (guidOf and guidOf()) or "?"
  db.pins[g] = db.pins[g] or {}
  return db.pins[g]
end

local function key(bag, slot) return bag .. ":" .. slot end
local function parse(k)
  local b, s = k:match("^(%-?%d+):(%d+)$")
  return tonumber(b), tonumber(s)
end

local function lastBag()
  return tonumber(rawget(_G, "NUM_TOTAL_EQUIPPED_BAG_SLOTS")) or tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4
end
local function slots(bag) return (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerNumSlots(bag)) or 0 end
local function itemAt(bag, slot) return C_Container.GetContainerItemID(bag, slot) end
local function locked(bag, slot)
  local i = C_Container.GetContainerItemInfo(bag, slot)
  return type(i) == "table" and i.isLocked == true
end

local function anyLocked()
  for bag = 0, lastBag() do
    for slot = 1, slots(bag) do if locked(bag, slot) then return true end end
  end
  return false
end

local function itemName(id)
  local get = (C_Item and C_Item.GetItemNameByID) or rawget(_G, "GetItemInfo")
  local name = get and get(id)
  return name or "that item"
end

-- The game's item buttons in your bags: the combined bag and the separate bag windows.
local function eachButton(fn)
  local seen = {}
  local function visit(frame)
    if not frame or seen[frame] then return end
    seen[frame] = true
    if frame.EnumerateValidItems then
      -- A bag window gives (index, button); the combined bag's button pool gives (button, true).
      for a, b in frame:EnumerateValidItems() do
        local btn = type(a) == "table" and a or b
        if type(btn) == "table" then fn(btn) end
      end
    else
      local name = frame.GetName and frame:GetName()
      if name then
        for i = 1, 40 do
          local b = rawget(_G, name .. "Item" .. i)
          if b then fn(b) end
        end
      end
    end
  end
  visit(rawget(_G, "ContainerFrameCombinedBags"))
  for i = 1, 13 do visit(rawget(_G, "ContainerFrame" .. i)) end
end

local function where(b)
  local bag = b.GetBagID and b:GetBagID()
  if bag == nil and b.GetParent and b:GetParent() and b:GetParent().GetID then bag = b:GetParent():GetID() end
  local slot = b.GetID and b:GetID()
  return bag, slot
end

local function paintButton(b)
  local mark = dressed[b]
  if not mark then return end
  local bag, slot = where(b)
  mark:SetShown(Pins.on() and bag ~= nil and slot ~= nil and Pins.list()[key(bag, slot)] ~= nil)
end

--- Shows the pin mark on pinned slots (and hooks Alt-click on buttons it hasn't seen yet).
function Pins.paint()
  if not db then return end
  eachButton(function(b)
    if not dressed[b] then Pins.dress(b) end
    paintButton(b)
  end)
end

--- Pins the item in a slot to it, or unpins the slot. False for an empty slot that wasn't pinned.
function Pins.toggle(bag, slot)
  local pins, k = Pins.list(), key(bag, slot)
  if pins[k] then
    pins[k] = nil
    say("unpinned: that slot sorts as usual again.")
  else
    local id = itemAt(bag, slot)
    if not id then return false end
    pins[k] = id
    say(itemName(id) .. " is pinned to its slot: after Clean Up Bags it goes back there. Alt-click it again to unpin.")
  end
  Pins.paint()
  return true
end

function Pins.dress(b)
  if dressed[b] or not (b.HookScript and b.CreateTexture) then return end
  local mark = b:CreateTexture(nil, "OVERLAY", nil, 7)
  mark:SetSize(14, 14)
  mark:SetPoint("TOPRIGHT", b, "TOPRIGHT", 1, 1)
  mark:SetTexture("Interface\\PetBattles\\PetBattle-LockIcon")
  mark:Hide()
  dressed[b] = mark
  b:HookScript("OnClick", function(self, mouse)
    if not (Pins.on() and mouse == "LeftButton" and IsAltKeyDown and IsAltKeyDown()) then return end
    if (IsShiftKeyDown and IsShiftKeyDown()) or (IsControlKeyDown and IsControlKeyDown()) then return end
    local bag, slot = where(self)
    if bag == nil or slot == nil then return end
    Pins.toggle(bag, slot)
    if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end   -- never leave it on the cursor
  end)
end

-- Where to take a pinned item from: a slot holding it that isn't already a pin of that item in place.
local function source(id, pins)
  for bag = 0, lastBag() do
    for slot = 1, slots(bag) do
      if itemAt(bag, slot) == id and pins[key(bag, slot)] ~= id and not locked(bag, slot) then return bag, slot end
    end
  end
end

local function finish()
  local n = 0
  for _ in pairs(run.back) do n = n + 1 end
  run = nil
  if n > 0 then routine(n == 1 and "put 1 pinned item back in its slot." or ("put " .. n .. " pinned items back in their slots.")) end
  Pins.paint()
end

--- One move toward every pinned item in its slot; calls itself again until all are back.
function Pins.step()
  if not run then return end
  if InCombatLockdown and InCombatLockdown() then owed, run = true, nil return end
  if (CursorHasItem and CursorHasItem()) or anyLocked() then C_Timer.After(STEP, Pins.step) return end
  local pins = Pins.list()
  for k, id in pairs(pins) do
    local bag, slot = parse(k)
    if bag and slot <= slots(bag) and itemAt(bag, slot) ~= id then
      local sb, ss = source(id, pins)
      if sb and run.moves < MAX_MOVES then
        C_Container.PickupContainerItem(sb, ss)
        C_Container.PickupContainerItem(bag, slot)   -- swaps with whatever the sort put there
        if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
        run.moves, run.back[k] = run.moves + 1, true
        C_Timer.After(STEP, Pins.step)
        return
      end
    end
  end
  finish()
end

--- Puts every pinned item back in its slot (after a sort).
function Pins.restore()
  if not (Pins.on() and next(Pins.list())) or run then return end
  run = { moves = 0, back = {} }
  Pins.step()
end

-- A sort is under way: wait until the bags stop changing, then put things back.
local function settle()
  local token = {}
  pending = token
  C_Timer.After(SETTLE, function()
    if pending ~= token then return end
    pending = nil
    Pins.restore()
  end)
end

local function sorted()
  if Pins.on() and next(Pins.list()) then settle() end
end

function Pins.setOn(on)
  db.ui.bagPins = on or nil
  say(on and "bag pins on: Alt-click an item in your bags to pin it to its slot; after Clean Up Bags it goes back there."
    or "bag pins off: Clean Up Bags sorts everything again (your pins are kept for next time).")
  Pins.paint()
end

function Pins.Start(database, guid)
  db, guidOf = database, guid
  local f = CreateFrame("Frame")
  f:RegisterEvent("BAG_UPDATE_DELAYED")
  f:RegisterEvent("PLAYER_REGEN_ENABLED")
  f:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
      if owed then owed = nil; Pins.restore() end
      return
    end
    if pending then settle() end   -- still sorting: wait for quiet again
    if Pins.on() then Pins.paint() end
  end)
  if hooksecurefunc then
    if C_Container and C_Container.SortBags then hooksecurefunc(C_Container, "SortBags", sorted) end
    if rawget(_G, "SortBags") then hooksecurefunc("SortBags", sorted) end
    if GameTooltip and GameTooltip.SetBagItem then
      hooksecurefunc(GameTooltip, "SetBagItem", function(tt, bag, slot)
        if Pins.on() and bag and slot and Pins.list()[key(bag, slot)] then
          tt:AddLine("Crewlog: pinned to this slot (Alt-click to unpin)", 1, 0.82, 0, true)
          tt:Show()
        end
      end)
    end
  end
  -- The bag windows fill their buttons as they open: hook and mark them then.
  local function watch(frame)
    if frame and frame.HookScript then
      frame:HookScript("OnShow", function() C_Timer.After(0, Pins.paint) end)
    end
  end
  watch(rawget(_G, "ContainerFrameCombinedBags"))
  for i = 1, 13 do watch(rawget(_G, "ContainerFrame" .. i)) end
  Pins.paint()
end

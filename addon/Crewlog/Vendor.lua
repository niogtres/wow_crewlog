-- At a vendor (both opt-in, off to start): sell your grey items and repair your gear with your own gold as the vendor's
-- window opens, and say in chat what it did. Shift held as you open the vendor leaves both to you that time.
local _, ns = ...
local U = ns.U
local Vendor = {}
ns.Vendor = Vendor

local say = U.say

local POOR = 0
local BUYBACK = 12   -- the vendor's Buyback tab holds the last 12 sold: one by one, never more, so all can come back

local db
local owed     -- repair cost waiting for the grey items' gold to arrive (PLAYER_MONEY), while the vendor is open
local atVendor

-- What went as planned ("sold 3 grey items"): said unless the player asked for quiet (db.ui.quiet).
local function routine(msg) if not (db and db.ui.quiet) then say(msg) end end

--- Copper as "1g 2s 3c".
function Vendor.money(copper)
  copper = math.floor(tonumber(copper) or 0)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "g" end
  if s > 0 then out[#out + 1] = s .. "s" end
  if c > 0 or #out == 0 then out[#out + 1] = c .. "c" end
  return table.concat(out, " ")
end

local function sellPrice(itemID)
  local get = (C_Item and C_Item.GetItemInfo) or rawget(_G, "GetItemInfo")
  if not (get and itemID) then return nil end
  return tonumber((select(11, get(itemID))))
end

--- Your grey items that sell: { bag, slot, count, price (copper each; nil until the item has loaded) }.
function Vendor.greys()
  local C, out = C_Container, {}
  if not (C and C.GetContainerNumSlots and C.GetContainerItemInfo) then return out end
  for bag = 0, tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4 do
    for slot = 1, C.GetContainerNumSlots(bag) or 0 do
      local info = C.GetContainerItemInfo(bag, slot)
      if type(info) == "table" and info.quality == POOR and not info.hasNoValue and not info.isLocked then
        out[#out + 1] = { bag = bag, slot = slot, count = info.stackCount or 1, price = sellPrice(info.itemID) }
      end
    end
  end
  return out
end

-- Sells up to BUYBACK grey items; returns how much gold they bring (nil when a price isn't known yet).
local function sellGreys()
  local C = C_Container
  if not (C and C.UseContainerItem) then return 0, 0 end
  local list, sold, worth = Vendor.greys(), 0, 0
  for i = 1, math.min(#list, BUYBACK) do
    local it = list[i]
    C.UseContainerItem(it.bag, it.slot)
    sold = sold + 1
    worth = (worth and it.price) and worth + it.price * it.count or nil
  end
  if sold == 0 then return 0, 0 end
  local items = sold == 1 and "1 grey item" or (sold .. " grey items")
  routine("sold " .. items .. (worth and worth > 0 and (" for " .. Vendor.money(worth)) or "")
    .. (#list > sold and string.format(" (%d more next time: the Buyback tab keeps %d)", #list - sold, BUYBACK) or "") .. ".")
  return sold, worth
end

local function repair(coming)
  if not (CanMerchantRepair and CanMerchantRepair()) then return end
  local cost, can = GetRepairAllCost()
  cost = tonumber(cost) or 0
  if not can or cost <= 0 then owed = nil return end
  local money = tonumber(GetMoney()) or 0
  if money >= cost then
    owed = nil
    RepairAllItems()   -- no argument: your own gold, never the guild's
    routine("repaired your gear for " .. Vendor.money(cost) .. ".")
  elseif coming and (coming == true or money + coming >= cost) then
    owed = cost        -- the grey items' gold is on its way
  else
    owed = nil
    say("repairs cost " .. Vendor.money(cost) .. ", more than you have: repair what matters by hand.")
  end
end

function Vendor.junkOn() return db ~= nil and db.ui.sellJunk == true end
function Vendor.repairOn() return db ~= nil and db.ui.repair == true end

function Vendor.setJunk(on)
  db.ui.sellJunk = on or nil
  say(on and "grey items are sold as you open a vendor (hold Shift as you open it to sell by hand)." or "grey items stay in your bags at vendors.")
end

function Vendor.setRepair(on)
  db.ui.repair = on or nil
  say(on and "your gear is repaired with your own gold as you open a vendor who repairs (hold Shift as you open it to skip)."
    or "no more repairs at vendors.")
end

local handlers = {
  MERCHANT_SHOW = function()
    atVendor, owed = true, nil
    if IsShiftKeyDown and IsShiftKeyDown() then return end
    local sold, worth = 0, 0
    if Vendor.junkOn() then sold, worth = sellGreys() end
    if Vendor.repairOn() then repair(sold > 0 and (worth or true) or nil) end
  end,
  PLAYER_MONEY = function()
    if not (owed and atVendor and Vendor.repairOn()) then return end
    if (tonumber(GetMoney()) or 0) >= owed then repair(nil) end
  end,
  MERCHANT_CLOSED = function()
    if owed then say("repairs cost " .. Vendor.money(owed) .. ", more than you have: repair what matters by hand.") end
    atVendor, owed = nil, nil
  end,
}

function Vendor.Start(database)
  db = database
  local f = CreateFrame("Frame")
  for ev in pairs(handlers) do f:RegisterEvent(ev) end
  f:SetScript("OnEvent", function(_, ev, ...) handlers[ev](...) end)
end

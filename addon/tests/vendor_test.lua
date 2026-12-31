-- At a vendor: grey items sold and gear repaired as the vendor opens, each opt-in; Shift leaves it to you.
-- Run: lua5.1 addon/tests/vendor_test.lua
local H = dofile("addon/tests/harness.lua")
local st = H.state

local passed, failed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end

-- Bags: bag 0 holds what the test puts in. Item 1: a grey (5s each), 2: a white, 3: a grey with no price.
local bag, used = {}, {}
local items = { [1] = { q = 0, price = 500 }, [2] = { q = 1, price = 900 }, [3] = { q = 0, price = 0, noValue = true } }
local money, repairCost, repaired, pending = 0, 0, 0, 0
local function pay() money = money + pending; pending = 0; H.fire("PLAYER_MONEY") end
C_Container = {
  GetContainerNumSlots = function(b) return b == 0 and 16 or 0 end,
  GetContainerItemInfo = function(b, s)
    local it = b == 0 and bag[s]
    if not it then return nil end
    return { itemID = it.id, quality = items[it.id].q, stackCount = it.count, hasNoValue = items[it.id].noValue }
  end,
  UseContainerItem = function(b, s)
    local it = bag[s]
    used[#used + 1] = s
    pending = pending + items[it.id].price * it.count   -- the gold arrives a moment later (pay())
    bag[s] = nil
  end,
}
C_Item = { GetItemInfo = function(id) return "Item " .. id, nil, nil, nil, nil, nil, nil, nil, nil, nil, items[id].price end }
GetMoney = function() return money end
CanMerchantRepair = function() return true end
GetRepairAllCost = function() return repairCost, repairCost > 0 end
RepairAllItems = function(guild) assert(not guild, "never the guild's gold"); repaired = repaired + 1; money = money - repairCost; repairCost = 0 end

local ns = H.load("Crewlog", { "Util.lua", "Sign.lua", "Store.lua", "Harvest.lua", "Collector.lua", "Runs.lua", "GuideData.lua", "Guides.lua", "Live.lua", "Crew.lua", "Next.lua", "Tooltips.lua", "Way.lua", "Vendor.lua", "Givers.lua", "Loot.lua", "Focus.lua", "Pins.lua", "Invites.lua", "Route.lua", "Arrow.lua", "UI.lua", "Bar.lua", "Core.lua" })
H.fire("ADDON_LOADED", "Crewlog")
H.fire("PLAYER_LOGIN")
local V = ns.Vendor
local function last() return H.chat[#H.chat] or "" end
local function fill() bag = { [1] = { id = 1, count = 2 }, [2] = { id = 2, count = 1 }, [3] = { id = 1, count = 1 }, [4] = { id = 3, count = 1 } } end

check(V.money(12345) == "1g 23s 45c" and V.money(500) == "5s" and V.money(0) == "0c", "money reads as g/s/c")

-- 1. Off to start: nothing happens.
fill(); repairCost = 100; money = 1000
H.fire("MERCHANT_SHOW")
check(#used == 0 and repaired == 0, "both off to start: nothing sold or repaired")
H.fire("MERCHANT_CLOSED")

-- 2. Turned on from the menu and /cl.
local vendorItem
for _, it in ipairs(ns.UI.MenuItems()) do if it.text == "At vendors" then vendorItem = it end end
check(vendorItem and #vendorItem.children == 5, "the menu has an At vendors submenu")
vendorItem.children[2].run()
check(V.junkOn() and vendorItem.children[2].isOn() and last():find("Shift", 1, true), "sell grey items: on, and says how to skip it")
SlashCmdList.CREWLOG("repair")
check(V.repairOn() and vendorItem.children[3].isOn(), "/cl repair turns repairs on")

-- 3. At a vendor: greys sold (not the white, not the one without a price), then repaired with your own gold.
H.fire("MERCHANT_SHOW")
check(table.concat(used, " ") == "1 3", "sold the two sellable grey stacks only")
check(H.chat[#H.chat - 1]:find("sold 2 grey items for 15s", 1, true), "says what they brought: " .. H.chat[#H.chat - 1])
check(repaired == 1 and last():find("repaired your gear for 1s", 1, true), "repaired and says the cost")
H.fire("MERCHANT_CLOSED")

-- 4. Shift held as it opens: left to you.
fill(); used = {}; repairCost = 100
H.shift = true
H.fire("MERCHANT_SHOW")
check(#used == 0 and repaired == 1, "Shift: nothing sold or repaired")
H.shift = false
H.fire("MERCHANT_CLOSED")

-- 5. Short of gold: the repair waits for the greys' gold, then goes through.
fill(); used = {}; money = 0; pending = 0; repairCost = 1200
H.fire("MERCHANT_SHOW")
check(repaired == 1, "not enough yet: waits for the sale")
pay()
check(repaired == 2 and last():find("repaired", 1, true), "repaired once the gold arrived")
H.fire("MERCHANT_CLOSED")

-- 6. Can't afford it even after the sale: says so, no repair.
fill(); used = {}; money = 0; repairCost = 100000
H.fire("MERCHANT_SHOW")
check(repaired == 2 and last():find("more than you have", 1, true), "too expensive: says so")
H.fire("MERCHANT_CLOSED")

-- 7. More greys than the Buyback tab holds: 12 sold, the rest next time.
bag = {}; used = {}
for s = 1, 14 do bag[s] = { id = 1, count = 1 } end
repairCost = 0
H.fire("MERCHANT_SHOW")
check(#used == 12 and last():find("2 more next time", 1, true), "never more than the Buyback tab keeps")
H.fire("MERCHANT_CLOSED")

-- 7b. Quiet (opt-in): nothing said for what went as planned, still a word when something needs you.
local quiet = vendorItem.children[5]
check(quiet.text == "Only tell me when something needs me" and not quiet.isOn(), "quiet in the At vendors menu, off to start")
quiet.run()
check(CrewlogDB.ui.quiet and quiet.isOn() and last():find("only tells you when something needs you", 1, true), "quiet on, says so")
fill(); used = {}; money = 1000; repairCost = 100
local said = #H.chat
H.fire("MERCHANT_SHOW")
check(#used == 2 and repaired == 3 and #H.chat == said, "quiet: sold and repaired without a word")
H.fire("MERCHANT_CLOSED")
fill(); used = {}; money = 0; repairCost = 100000
H.fire("MERCHANT_SHOW")
check(#H.chat == said + 1 and last():find("more than you have", 1, true), "quiet: still says when it couldn't repair")
H.fire("MERCHANT_CLOSED")
SlashCmdList.CREWLOG("quiet")
check(not CrewlogDB.ui.quiet, "/cl quiet turns it off")
repairCost = 0

-- 8. Off again.
SlashCmdList.CREWLOG("junk")
SlashCmdList.CREWLOG("repair")
used = {}
H.fire("MERCHANT_SHOW")
check(#used == 0 and not V.junkOn() and not V.repairOn(), "turned off: nothing sold")
SlashCmdList.CREWLOG("status")
check(table.concat(H.chat, "\n"):find("at vendors: sell grey items off · repair off", 1, true), "/cl status shows both")

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

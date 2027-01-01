-- For the website's guides (0.9.43+): which profession recipes the toon knows (rec.recipes, spell ids) and how many it
-- has of the few items the guides ask for (rec.items, item id = count), so the guide pages tick those steps off.
-- Recipes come from two places: asking the game about each recipe of the guides (GuideData.lua), and every recipe the
-- profession window lists as learned whenever it's open (kept in rec.tradeRecipes, since the window shows one
-- profession at a time). Nothing shows in game.
local _, ns = ...
local U, S, C = ns.U, ns.Store, ns.Collector
local G = {}
ns.Guides = G

G.BAG_DEBOUNCE = 2
G.TRADE_DEBOUNCE = 1
-- Fishing poles, Shiny Bauble, Bright Baubles, Alterac Swiss, Giant Egg, Zesty Clam Meat; Linen, Wool, Silk,
-- Mageweave and Runecloth, and the Expert First Aid book (GuideProgress.cs)
G.ITEMS = { 6256, 6365, 6366, 6367, 12225, 19022, 19970, 6529, 6532, 8932, 12207, 7974,
  2589, 2592, 4306, 4338, 14047, 16084 }

local function rec() local db, guid = C.db(), C.guid() return db and guid and S.char(db, guid) end

local function knows(id)
  if IsPlayerSpell then
    local ok, yes = pcall(IsPlayerSpell, id)
    if ok and yes then return true end
  end
  if IsSpellKnown then
    local ok, yes = pcall(IsSpellKnown, id)
    if ok and yes then return true end
  end
  return false
end

--- The recipes the toon knows: the guides' ones the game says it knows, plus what profession windows listed.
function G.noteRecipes()
  local r = rec()
  if not r then return end
  local set = {}
  for id in pairs(r.tradeRecipes or {}) do set[id] = true end
  for _, id in ipairs(ns.GuideRecipes or {}) do if knows(id) then set[id] = true end end
  local list = {}
  for id in pairs(set) do list[#list + 1] = id end
  table.sort(list)
  r.recipes = list
end

-- The open profession window: every learned recipe in it (the modern API, else the classic one).
local function readTradeWindow()
  local found = {}
  if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then
    local ok, ids = pcall(C_TradeSkillUI.GetAllRecipeIDs)
    if ok and type(ids) == "table" then
      for _, id in ipairs(ids) do
        local info = C_TradeSkillUI.GetRecipeInfo and C_TradeSkillUI.GetRecipeInfo(id)
        if info and info.learned then found[#found + 1] = id end
      end
    end
  end
  if #found == 0 and GetNumTradeSkills and GetTradeSkillInfo then
    for i = 1, GetNumTradeSkills() or 0 do
      local _, kind = GetTradeSkillInfo(i)
      local link = kind ~= "header" and GetTradeSkillRecipeLink and GetTradeSkillRecipeLink(i)
      local id = type(link) == "string" and tonumber(link:match("enchant:(%d+)") or link:match("spell:(%d+)"))
      if id then found[#found + 1] = id end
    end
  end
  return found
end

function G.noteTradeWindow()
  local r = rec()
  if not r then return end
  local found = readTradeWindow()
  if #found == 0 then return end
  r.tradeRecipes = r.tradeRecipes or {}
  for _, id in ipairs(found) do r.tradeRecipes[id] = true end
  G.noteRecipes()
end

local function count(id)
  local get = (C_Item and C_Item.GetItemCount) or GetItemCount
  local n = 0
  if get then
    local ok, v = pcall(get, id, true)
    if ok and type(v) == "number" then n = v end
  end
  local worn = (C_Item and C_Item.IsEquippedItem) or IsEquippedItem
  if n == 0 and worn then
    local ok, yes = pcall(worn, id)
    if ok and yes then n = 1 end
  end
  return n
end

function G.noteItems()
  local r = rec()
  if not r then return end
  local items = {}
  for _, id in ipairs(G.ITEMS) do
    local n = count(id)
    if n > 0 then items[id] = n end
  end
  r.items = items
end

function G.note()
  G.noteRecipes()
  G.noteItems()
end

local function later(key, delay, fn) U.debounce(key, delay, fn) end

G.handlers = {
  BAG_UPDATE_DELAYED = function() later("guideItems", G.BAG_DEBOUNCE, G.noteItems) end,
  PLAYER_EQUIPMENT_CHANGED = function() later("guideItems", G.BAG_DEBOUNCE, G.noteItems) end,
  TRADE_SKILL_SHOW = function() later("guideTrade", G.TRADE_DEBOUNCE, G.noteTradeWindow) end,
  TRADE_SKILL_LIST_UPDATE = function() later("guideTrade", G.TRADE_DEBOUNCE, G.noteTradeWindow) end,
  LEARNED_SPELL_IN_TAB = function() later("guideRecipes", G.TRADE_DEBOUNCE, G.noteRecipes) end,
  NEW_RECIPE_LEARNED = function() later("guideRecipes", G.TRADE_DEBOUNCE, G.noteRecipes) end,
  -- one last look when the game saves (a sync's /reload, logging out)
  PLAYER_LEAVING_WORLD = function() pcall(G.note) end,
}
for ev, fn in pairs(G.handlers) do
  local mine = C.handlers[ev]
  C.handlers[ev] = mine and function(...) mine(...) fn(...) end or fn
end

--- For /cl debug.
function G.debugLine()
  local r = rec()
  local n, t = 0, 0
  for _ in pairs((r and r.tradeRecipes) or {}) do t = t + 1 end
  n = r and r.recipes and #r.recipes or 0
  local items = 0
  for _ in pairs((r and r.items) or {}) do items = items + 1 end
  return string.format("guides: %d recipe(s) known (%d seen in profession windows) · %d guide item(s) with you · IsPlayerSpell %s",
    n, t, items, IsPlayerSpell and "yes" or "no")
end

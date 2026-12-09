-- In-game entry points: a minimap button and the addon compartment. "Sync" = ReloadUI(), the only moment
-- WoW writes SavedVariables to disk for the Crewlog client to pick up (besides logout).
local ADDON, ns = ...
local U, S, Crew = ns.U, ns.Store, ns.Crew
local UI = {}
ns.UI = UI

local GOLD, MUTED = U.C.GOLD, U.C.MUTED
local ICON = "Interface\\AddOns\\Crewlog\\media\\minimap"
local db

local say = U.say

-- Sync = reload the UI (saves SavedVariables). Never in combat: a reload mid-fight is worse than waiting.
local pendingAfterCombat = false
-- A sync that sends updates gets news back: the app uploads them, the website works out the crew's progress and
-- routes, and the app brings that back a few seconds later, but the game only reads it at the next reload. So remember
-- when updates went out, and after the reload pulse the Sync buttons until the news is in (UI.CheckReturns).
local RETURN_WAIT = 600   -- seconds: past this, the app isn't bringing anything back (not running?); stop asking
local function markSync()
  local events, harvest = S.pendingCount(db)
  if events + harvest > 0 and not db.ui.syncSentAt then db.ui.syncSentAt = U.now() end
  db.ui.syncAt = U.now()   -- the reload is a sync: the greeting after it says so (Core)
end

--- Whether a sync sent updates whose news hasn't reached the game yet (the Inbox that loaded is older).
function UI.newsOnItsWay()
  local sent = db and db.ui.syncSentAt
  if not sent then return false end
  local inbox = U.inbox()
  return (inbox and inbox.generatedAt or 0) < sent and U.now() - sent < RETURN_WAIT
end

function UI.Sync(skipConfirm)
  if InCombatLockdown and InCombatLockdown() then
    pendingAfterCombat = true
    say("In combat. Crewlog will offer to sync as soon as the fight is over.")
    return
  end
  if skipConfirm or not StaticPopup_Show then
    markSync()
    ReloadUI()
    return
  end
  StaticPopup_Show("CREWLOG_SYNC")
end

if StaticPopupDialogs then
  StaticPopupDialogs.CREWLOG_SYNC = {
    text = "Sync Crewlog now?\n\nYour UI reloads for a moment so the Crewlog app can pick up your progress.",
    button1 = "Sync",
    button2 = "Not now",
    OnAccept = function() markSync() ReloadUI() end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
  }
end

function UI.Tooltip(tt)
  local events, harvest = S.pendingCount(db)
  local guid = ns.Collector.guid()
  local rec = guid and db.chars[guid]
  tt:AddLine(GOLD .. "Crewlog|r")
  if events + harvest > 0 then
    tt:AddLine(string.format("%d update(s) waiting to sync", events + harvest), 1, 1, 1)
  else
    tt:AddLine("Everything synced", 1, 1, 1)
  end
  if UI.newsOnItsWay() then
    tt:AddLine(GOLD .. "Your updates went out: sync again in a moment to get your crew's news back|r", 1, 1, 1, true)
  end
  if rec then tt:AddLine(MUTED .. string.format("%s · %d quests done", rec.name or "?", #rec.completed)) end
  tt:AddLine(MUTED .. U.inboxAge(db.lastInbox))
  Crew.tooltip(tt, guid)
  tt:AddLine(" ")
  tt:AddLine(GOLD .. "Click|r for the menu: sync, crew, next up, route on map, options", 1, 1, 1)
  tt:AddLine(GOLD .. "Shift-click|r to sync right away", 1, 1, 1)
  tt:AddLine(GOLD .. "Right-click|r for your crew", 1, 1, 1)
  tt:AddLine(MUTED .. "Drag to move · logging out syncs too")
end

-- The compass menu: everything /cl can do, one click away ---------------------------------------

-- What the menu offers, in order. Checkboxes carry isOn; the rest just run. A hint shows as the entry's tooltip.
function UI.MenuItems()
  local Live, guid = ns.Live, ns.Collector.guid
  return {
    { text = "Sync now", hint = "Reloads your UI for a moment, so the Crewlog app can pick up your progress. Shift-click on the compass does the same.",
      run = function() UI.Sync(true) end },
    { text = "Crew window", hint = "Your journal crew, and crewmates in your group running Crewlog, live", run = function() Crew.Show(guid(), "crew") end },
    { text = "Next up", hint = "What to pick up next where you are", run = function() Crew.Show(guid(), "next") end },
    UI.RouteItem(),
    { text = "Crew", hint = "What Crewlog shows and shares of your crew", children = {
      { title = "With your crew" },
      { text = "Crew on quest tooltips", hint = "Who in your crew has a quest, and how far they are, when you point at it",
        isOn = function() return ns.Tooltips.on() end, run = function() ns.Tooltips.setOn(not ns.Tooltips.on()) end },
      { text = "Upload my crew's progress", hint = "While you're grouped, your syncs carry crewmates' progress to the website, for those who allow it",
        isOn = function() return Live.relayOn() == true end, run = function() Live.setRelay(not Live.relayOn()) end },
      { title = "Crewmates in your group running Crewlog" },
      { text = "Crewmate colours", hint = "Each of them gets their own colour, the same for everyone running Crewlog",
        isOn = function() return db.ui.colors == true end, run = function() Live.setColors(not db.ui.colors) end },
      { text = "Markers over crewmates", hint = "A compass over their heads. Turns on friendly nameplates (off again with the markers, unless you had them on).",
        isOn = function() return db.ui.markers == true end, run = function() Live.setMarkers(not db.ui.markers) end },
    } },
    UI.VendorItem(),
    UI.GiversItem(),
    { text = "Invites only from people I know", hint = "Group and guild invites from anyone but friends, your guild, your crew and people you whispered with in the last 90 minutes are declined",
      isOn = function() return ns.Invites.on() end, run = function() ns.Invites.setOn(not ns.Invites.on()) end },
    { text = "Quest tracker: this zone", hint = "Show the quests of the zone you're in, and none from elsewhere", children = {
      { text = "Track this zone's quests now", hint = "Untracks quests from other zones, tracks all of this one's",
        run = function() ns.Focus.run(false) end },
      { text = "Each time I come into a zone", hint = "Does the same by itself whenever you enter another zone",
        isOn = function() return ns.Focus.autoOn() end, run = function() ns.Focus.setAuto(not ns.Focus.autoOn()) end },
    } },
    { text = "Safer loot rolls", hint = "Big Greed and Pass buttons under each roll; Need only with Shift held",
      isOn = function() return ns.Loot.on() end, run = function() ns.Loot.setOn(not ns.Loot.on()) end },
    { text = "Bag pins", hint = "Alt-click an item in your bags to pin it to its slot: after Clean Up Bags it goes back there",
      isOn = function() return ns.Pins.on() end, run = function() ns.Pins.setOn(not ns.Pins.on()) end },
    { text = "Hotbar", hint = "A small bar with Sync now and three buttons you choose (right-click one). Drag it anywhere.",
      isOn = function() return ns.Bar.on() end, run = function() ns.Bar.setOn(not ns.Bar.on()) end },
    { text = "Hide minimap button", hint = "/cl minimap brings it back", run = function() UI.SetMinimapShown(false) end },
  }
end

-- Quiet: at vendors and quest givers, a line in chat only when something waits for you.
function UI.quietOn() return db ~= nil and db.ui.quiet == true end

function UI.setQuiet(on)
  db.ui.quiet = on or nil
  say(on and "quiet: at vendors and quest givers Crewlog only tells you when something needs you."
    or "Crewlog tells you again what it does at vendors and quest givers.")
end

local function quietItem()
  return { text = "Only tell me when something needs me",
    hint = "No line in chat for what went as planned (sold, repaired, accepted, turned in), only when something waits for you",
    isOn = function() return UI.quietOn() end, run = function() UI.setQuiet(not UI.quietOn()) end }
end

-- "Route on map": which route to show (the toon's own, "Just me", and one per journal that has a route), then the
-- options for it and Clear, in groups. A submenu in the game's own menu (and the world map's route bar opens the same);
-- the fallback menu lists the entries inline. An entry is a route choice (radio), an option (isOn), a title, a
-- divider or just something to run.
function UI.RouteItem()
  local Route = ns.Route
  local children = { { title = "Show" } }
  for _, j in ipairs(Route.journals()) do
    local key = j.key
    children[#children + 1] = { text = j.title, hint = #j.route.stops .. " stops in " .. j.route.zone, radio = true,
      isOn = function() return Route.selected() == key end,
      run = function() if Route.selected() ~= key then Route.show(key) end end }   -- Clear route takes it off
  end
  if #children == 1 then
    children[2] = { text = "No routes yet", hint = "sync with quests in your log", run = function()
      say("no route yet. Routes come from the Crewlog app after a sync (they need quests in one zone).")
    end }
  end
  if Route.current() then
    children[#children + 1] = { divider = true }
    children[#children + 1] = { title = "Options" }
    children[#children + 1] = { text = "Arrow to the next stop", hint = "Points to the next stop; drag it to move it",
      isOn = function() return ns.Arrow.on() end, run = function() ns.Arrow.setOn(not ns.Arrow.on()) end }
    children[#children + 1] = { divider = true }
    children[#children + 1] = { text = "Sort quest tracker by route", hint = "Once: the quests of the next stops first",
      run = function() Route.sortTracker() end }
    children[#children + 1] = { text = "Clear route", hint = "Takes the route off the map", run = function() Route.clear() end }
  end
  return { text = "Route on map", hint = "A route from the Crewlog app on your world map, with an arrow to the next stop", children = children }
end

-- "At vendors": selling grey items and repairing as a vendor opens (Vendor.lua), each opt-in.
function UI.VendorItem()
  local V = ns.Vendor
  return { text = "At vendors", hint = "Sell grey items and repair as you open a vendor", children = {
    { title = "As you open a vendor" },
    { text = "Sell grey items", hint = "Up to 12 at a time, so all can be bought back",
      isOn = function() return V.junkOn() end, run = function() V.setJunk(not V.junkOn()) end },
    { text = "Repair with your gold", hint = "Your own gold, never the guild's",
      isOn = function() return V.repairOn() end, run = function() V.setRepair(not V.repairOn()) end },
    { title = "Hold Shift as you open it to do it yourself" },
    quietItem(),
  } }
end

-- "At quest givers": accepting and turning in quests (Givers.lua), each opt-in.
function UI.GiversItem()
  local G = ns.Givers
  return { text = "At quest givers", hint = "Accept and turn in quests as you talk to a quest giver", children = {
    { title = "As you talk to a quest giver" },
    { text = "Accept quests", hint = "Not group, PvP, escort or low-level ones your crew doesn't have",
      isOn = function() return G.acceptOn() end, run = function() G.setAccept(not G.acceptOn()) end },
    { text = "Turn in quests", hint = "Not when it costs gold or items, offers a choice of rewards, or a crewmate on it isn't done yet",
      isOn = function() return G.turnInOn() end, run = function() G.setTurnIn(not G.turnInOn()) end },
    { title = "A turn-in waits for crewmates on the same quest" },
    { title = "Hold Shift as you talk to do it yourself" },
    quietItem(),
  } }
end

-- An entry's hint as its tooltip in the game's menu.
local function setTip(desc, it)
  if not (it.hint and type(desc) == "table" and desc.SetTooltip) then return end
  desc:SetTooltip(function(tooltip)
    if GameTooltip_SetTitle then GameTooltip_SetTitle(tooltip, it.text) else tooltip:SetText(it.text) end
    if GameTooltip_AddNormalLine then GameTooltip_AddNormalLine(tooltip, it.hint, true) else tooltip:AddLine(it.hint, 1, 1, 1, true) end
  end)
end

-- A route choice shows how many stops and where right in its label; other hints are tooltips.
local function label(c)
  if c.radio and c.hint then return c.text .. " " .. MUTED .. c.hint .. "|r" end
  return c.text
end

--- Fills one of the game's menus (a root or submenu description) with entries (default: the route's).
function UI.FillRouteMenu(desc, children)
  local close = function() return MenuResponse and MenuResponse.Close end
  for _, c in ipairs(children or UI.RouteItem().children) do
    if c.divider then desc:CreateDivider()
    elseif c.title then desc:CreateTitle(c.title)
    elseif c.radio then desc:CreateRadio(label(c), c.isOn, function() c.run(); return close() end)   -- the options change with it
    elseif c.isOn then setTip(desc:CreateCheckbox(c.text, c.isOn, c.run), c)
    else setTip(desc:CreateButton(c.text, c.run), c) end
  end
end

-- Flattens submenus for the fallback menu: each submenu's name as a heading, its titles kept, its entries under it.
local function flat(items)
  local out = {}
  for _, it in ipairs(items) do
    if it.children then
      out[#out + 1] = { heading = it.text }
      for _, c in ipairs(it.children) do
        if c.title then out[#out + 1] = { note = c.title }
        elseif c.text then out[#out + 1] = { text = c.text, hint = c.hint, isOn = c.isOn, radio = c.radio, run = c.run, indent = true } end
      end
    else
      out[#out + 1] = it
    end
  end
  return out
end

local menuFrame
-- The game's own context menu where it exists (modern client), else a small menu of our own.
function UI.Menu(anchor)
  local items = UI.MenuItems()
  if MenuUtil and MenuUtil.CreateContextMenu then
    MenuUtil.CreateContextMenu(anchor, function(_, root)
      root:CreateTitle("Crewlog")
      for _, it in ipairs(items) do
        if it.children then
          local sub = root:CreateButton(it.text)
          setTip(sub, it)
          UI.FillRouteMenu(sub, it.children)
        elseif it.isOn then setTip(root:CreateCheckbox(it.text, it.isOn, it.run), it)
        else setTip(root:CreateButton(it.text, it.run), it) end
      end
    end)
    return "native"
  end
  items = flat(items)
  if not menuFrame then
    menuFrame = CreateFrame("Frame", "CrewlogMenu", UIParent, "TooltipBackdropTemplate")
    menuFrame:SetFrameStrata("DIALOG")
    menuFrame:SetClampedToScreen(true)
    menuFrame:EnableMouse(true)
    menuFrame.buttons = {}
    tinsert(UISpecialFrames, "CrewlogMenu") -- Escape closes it
    local title = menuFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Crewlog")
    -- A click anywhere else closes it, where the game says so.
    if pcall(menuFrame.RegisterEvent, menuFrame, "GLOBAL_MOUSE_DOWN") then
      menuFrame:SetScript("OnEvent", function(self) if self:IsShown() and not self:IsMouseOver() then self:Hide() end end)
    end
  end
  for i, it in ipairs(items) do
    local b = menuFrame.buttons[i]
    if not b then
      b = CreateFrame("Button", nil, menuFrame)
      b:SetSize(230, 20)
      b:SetPoint("TOPLEFT", 10, -10 - i * 20)
      b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
      b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      b.label:SetPoint("LEFT", 4, 0)
      menuFrame.buttons[i] = b
    end
    if it.heading or it.note then
      b.label:SetText(it.heading and (GOLD .. it.heading .. "|r") or ("  " .. MUTED .. it.note .. "|r"))
      b:SetScript("OnClick", nil)
      b:SetScript("OnEnter", nil)
      b:EnableMouse(false)
    else
      b.label:SetText((it.indent and "  " or "") .. (it.isOn and ((it.isOn() and "|cff6DCFC4[x]|r " or "|cff8FA39C[ ]|r ")) or "") .. label(it))
      b:EnableMouse(true)
      b:SetScript("OnClick", function() menuFrame:Hide(); it.run() end)
      b:SetScript("OnEnter", function(self)
        if not it.hint or it.radio then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(it.text, 1, 1, 1)
        GameTooltip:AddLine(it.hint, 0.9, 0.93, 0.92, true)
        GameTooltip:Show()
      end)
    end
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b:Show()
  end
  for i = #items + 1, #menuFrame.buttons do menuFrame.buttons[i]:Hide() end
  menuFrame.count = #items
  menuFrame:SetSize(260, 20 + (#items + 1) * 20)
  menuFrame:ClearAllPoints()
  menuFrame:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
  menuFrame:Show()
  return "own", menuFrame
end

-- Minimap button ---------------------------------------------------------------------------

local button
local function place()
  local angle = math.rad(db.ui.minimapAngle or 225)
  local r = (Minimap:GetWidth() / 2) + 10
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * r, math.sin(angle) * r)
end

local function createMinimapButton()
  if not Minimap or button then return end
  button = CreateFrame("Button", "CrewlogMinimapButton", Minimap)
  button:SetSize(32, 32)
  button:SetFrameStrata("MEDIUM")
  button:SetFrameLevel(8)
  button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  button:RegisterForDrag("LeftButton")
  local icon = button:CreateTexture(nil, "ARTWORK")
  icon:SetAllPoints()
  icon:SetTexture(ICON)
  button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

  button:SetScript("OnClick", function(self, mouse)
    if mouse == "RightButton" then Crew.Toggle(ns.Collector.guid(), "crew") return end
    if IsShiftKeyDown and IsShiftKeyDown() then UI.Sync(true) return end
    UI.Menu(self)
  end)
  button:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    UI.Tooltip(GameTooltip)
    GameTooltip:Show()
  end)
  button:SetScript("OnLeave", function() GameTooltip:Hide() end)
  button:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local cx, cy = GetCursorPosition()
      local scale = Minimap:GetEffectiveScale()
      db.ui.minimapAngle = math.deg(math.atan2(cy / scale - my, cx / scale - mx))
      place()
    end)
  end)
  button:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  place()
  if db.ui.hideMinimap then button:Hide() end
end

-- Addon compartment (modern client's addon dropdown); the TOC points here.
function Crewlog_OnAddonCompartmentClick(_, mouse, menuButton)
  if mouse == "RightButton" then Crew.Toggle(ns.Collector.guid(), "crew") return end
  if IsShiftKeyDown and IsShiftKeyDown() then UI.Sync(true) return end
  UI.Menu(menuButton or button or UIParent)
end

function Crewlog_OnAddonCompartmentEnter(_, menuButton)
  GameTooltip:SetOwner(menuButton, "ANCHOR_LEFT")
  UI.Tooltip(GameTooltip)
  GameTooltip:Show()
end

function Crewlog_OnAddonCompartmentLeave() GameTooltip:Hide() end

function UI.SetMinimapShown(shown)
  db.ui.hideMinimap = not shown
  if button then if shown then button:Show() else button:Hide() end end
  say(shown and "minimap button shown." or "minimap button hidden: |cffF2C25B/cl minimap|r shows it again.")
end

-- The pulse: a gold glow that breathes on the Sync buttons (the compass, and the hotbar's when it's out).
local pulse
local glowOf = setmetatable({}, { __mode = "k" })   -- button -> its glow texture
local function glowOn(b)
  if not b then return nil end
  if not glowOf[b] then
    local g = b:CreateTexture(nil, "OVERLAY")
    g:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    g:SetBlendMode("ADD")
    g:SetVertexColor(0.89, 0.64, 0.10)
    g:SetPoint("CENTER")
    local w, h = b:GetSize()
    g:SetSize((tonumber(w) or 32) * 1.9, (tonumber(h) or 32) * 1.9)
    glowOf[b] = g
  end
  glowOf[b]:Show()
  return glowOf[b]
end

function UI.Pulse(seconds)
  pulse = pulse or CreateFrame("Frame")
  local glows = { glowOn(button), glowOn(ns.Bar and ns.Bar.syncButton and ns.Bar.syncButton()) }
  local t = 0
  pulse:SetScript("OnUpdate", function(self, elapsed)
    t = t + (elapsed or 0)
    local done = t >= seconds or not UI.newsOnItsWay()
    for _, g in pairs(glows) do
      if done then g:Hide() else g:SetAlpha(0.25 + 0.75 * math.abs(math.sin(t * math.pi))) end
    end
    if done then self:SetScript("OnUpdate", nil) end
  end)
  UI.pulsing = true
end

--- After a reload: if the sync before it sent updates and their news isn't in yet, pulse the Sync buttons for 10 s and
--- say so once; forget it once the news is in (or it's been too long).
function UI.CheckReturns()
  if not db.ui.syncSentAt then return end
  if not UI.newsOnItsWay() then db.ui.syncSentAt = nil return end
  say("your updates went to the website. Sync again in a moment to get your crew's news back (the Sync button glows).")
  UI.Pulse(10)
end

function UI.Start(theDb)
  db = theDb
  db.ui = db.ui or {}
  createMinimapButton()
end

-- Offer the postponed sync once combat ends.
function UI.OnCombatEnded()
  if pendingAfterCombat then
    pendingAfterCombat = false
    UI.Sync(false)
  end
end

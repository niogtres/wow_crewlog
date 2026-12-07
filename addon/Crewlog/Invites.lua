-- Invites (off until turned on: compass menu, or /cl invites): group and guild invites only from people you know.
-- Who counts: friends, Battle.net friends, your guild (group invites), your journal crew, and whoever you whispered
-- with in the last 90 minutes. Anyone else's invite is declined, and chat says so. While you use the Group Finder (listed,
-- or applied to a group) group invites get through: strangers inviting you is the point there.
local _, ns = ...
local U = ns.U
local Invites = {}
ns.Invites = Invites

local WHISPER_KEEP = 90 * 60   -- seconds a whisper partner may invite you
local db

function Invites.on() return db ~= nil and db.ui.invites == true end

function Invites.setOn(on)
  db.ui.invites = on or nil
  if not on then db.whispers = nil end   -- nothing kept about whispers while it's off
  U.say(on and "invites: only friends, your guild, your crew and people you whispered with in the last 90 minutes can invite you to a group or guild; other invites are declined (not while you use the Group Finder)."
    or "invites: everyone's invites reach you again.")
end

-- A name as the game shows it, without the realm, lowercase (Forever's realm names are empty anyway).
local function key(name)
  name = U.plain(name)
  if type(name) ~= "string" or name == "" then return nil end
  if Ambiguate then name = Ambiguate(name, "none") end
  return (name:match("^([^%-]+)") or name):lower()
end

-- Whisper partners --------------------------------------------------------------------------------
-- Kept in the saved data so a sync's reload doesn't forget them: GUIDs and names with the time, only on this PC (the
-- app doesn't read them), dropped after 90 minutes.

local function prune()
  local now = U.now()
  for k, t in pairs(db.whispers or {}) do
    if type(t) ~= "number" or now - t > WHISPER_KEEP then db.whispers[k] = nil end
  end
end

function Invites.whispered(name, guid)
  db.whispers = db.whispers or {}
  local now = U.now()
  if guid and guid ~= "" then db.whispers[guid] = now end
  if key(name) then db.whispers[key(name)] = now end
end

local function recentWhisper(name, guid)
  local w = db.whispers
  if not w then return false end
  local now = U.now()
  local function fresh(k) return k and type(w[k]) == "number" and now - w[k] <= WHISPER_KEEP end
  return fresh(guid) or fresh(key(name))
end

-- Who may invite ----------------------------------------------------------------------------------

-- The game's own checks, kept from throwing (an odd argument must never break an invite).
local function ask(fn, ...)
  if not fn then return nil end
  local ok, r = pcall(fn, ...)
  return ok and r or nil
end

local function friend(name, guid)
  local FL = C_FriendList
  if FL then
    if guid and ask(FL.IsFriend, guid) then return true end
    if FL.GetNumFriends and FL.GetFriendInfoByIndex then
      for i = 1, FL.GetNumFriends() or 0 do
        local f = FL.GetFriendInfoByIndex(i)
        if f and key(f.name) == key(name) then return true end
      end
    end
  end
  return false
end

local function bnetFriend(name, guid)
  local BN = C_BattleNet
  if not BN then return false end
  if guid and BN.GetAccountInfoByGUID then
    local a = ask(BN.GetAccountInfoByGUID, guid)
    if a and a.isFriend ~= false then return true end
  end
  if BNGetNumFriends and BN.GetFriendNumGameAccounts and BN.GetFriendGameAccountInfo then
    for i = 1, (BNGetNumFriends()) or 0 do
      for j = 1, BN.GetFriendNumGameAccounts(i) or 0 do
        local g = BN.GetFriendGameAccountInfo(i, j)
        if g and g.characterName and key(g.characterName) == key(name) then return true end
      end
    end
  end
  return false
end

local function guildmate(guid) return guid ~= nil and ask(IsGuildMember, guid) == true end

local function crewmate(name, guid)
  local inbox = U.inbox()
  for _, j in ipairs((inbox and inbox.journals) or {}) do
    for _, t in ipairs(j.toons or {}) do
      if guid and t.guid == guid then return true end
      if key(t.name) and key(t.name) == key(name) then return true end
    end
  end
  return false
end

-- A player GUID, or nil: the invite events differ between clients (Forever's group invite has no GUID where the
-- retail one has it), so only a real "Player-…" counts.
local function playerGuid(v) v = U.plain(v) return type(v) == "string" and v:find("^Player%-") and v or nil end

-- The Group Finder: listed there yourself, or applied to a group, and strangers inviting you is the point. Either one
-- lets group invites through (while it lasts, and a few minutes after: the invite can come just as the listing ends).
local FINDER_GRACE = 5 * 60
local finderSeen = 0
local function usingGroupFinder()
  local L = C_LFGList
  local using = false
  if L then
    if ask(L.HasActiveEntryInfo) then using = true end
    local apps = ask(L.GetApplications)
    if type(apps) == "table" and #apps > 0 then using = true end
  end
  if using then finderSeen = U.now() end
  return using or (finderSeen > 0 and U.now() - finderSeen <= FINDER_GRACE)
end
Invites.usingGroupFinder = usingGroupFinder

--- Why this person may invite you ("friend", "guild", …), or nil when they're a stranger.
function Invites.knows(name, guid)
  guid = playerGuid(guid)
  if friend(name, guid) then return "friend" end
  if bnetFriend(name, guid) then return "Battle.net friend" end
  if guildmate(guid) then return "guild" end
  if crewmate(name, guid) then return "crew" end
  if recentWhisper(name, guid) then return "whispered" end
  return nil
end

-- The invites --------------------------------------------------------------------------------------

local function decline(kind, name)
  if kind == "group" then
    if DeclineGroup then DeclineGroup() end
    if StaticPopup_Hide then StaticPopup_Hide("PARTY_INVITE") end
  else
    if DeclineGuild then DeclineGuild() end
    if StaticPopup_Hide then StaticPopup_Hide("GUILD_INVITE") end
  end
  U.say(string.format("declined a %s invite from %s: not a friend, guildmate, crewmate or someone you whispered with. (/cl invites lets everyone's through)",
    kind, U.plain(name) or "someone"))
end

--- An invite came in: decline it unless invites are open or the inviter is someone you know. Returns true if declined.
function Invites.handle(kind, name, guid)
  if not Invites.on() then return false end
  -- Anything going wrong lets the invite through, as if Crewlog weren't there.
  local ok, known = pcall(function()
    prune()
    if kind == "group" and usingGroupFinder() then return "group finder" end
    return Invites.knows(name, guid)
  end)
  if not ok or known then return false end
  decline(kind, name)
  return true
end

function Invites.Start(theDb)
  db = theDb
  db.ui = db.ui or {}
  if db.whispers then prune() end
  local f = CreateFrame("Frame")
  for _, ev in ipairs({ "PARTY_INVITE_REQUEST", "GUILD_INVITE_REQUEST", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM" }) do
    pcall(f.RegisterEvent, f, ev)
  end
  f:SetScript("OnEvent", function(_, event, ...)
    if event == "PARTY_INVITE_REQUEST" then
      -- (name, …): the GUID's place differs between clients, so take the first value that is one.
      local guid
      for i = 2, select("#", ...) do
        local v = playerGuid((select(i, ...)))
        if v then guid = v break end
      end
      Invites.handle("group", (...), guid)
    elseif event == "GUILD_INVITE_REQUEST" then
      Invites.handle("guild", (...), nil)   -- a guild invite carries only the inviter's name
    else
      -- Whispers, both ways: (text, sender, …, guid as the 12th). Only remembered while the setting is on.
      if not Invites.on() then return end
      local _, who, _, _, _, _, _, _, _, _, _, guid = ...
      Invites.whispered(who, playerGuid(guid))
    end
  end)
end

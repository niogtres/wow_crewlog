-- Invites only from people you know (opt-in): friends, Battle.net friends, guild, journal crew and whisper partners of
-- the last 90 minutes; anyone else's group or guild invite is declined, and chat says so.
-- Run: lua5.1 addon/tests/invites_test.lua
local H = dofile("addon/tests/harness.lua")
local st = H.state

local passed, failed = 0, 0
local function check(cond, msg)
  if cond then passed = passed + 1 else failed = failed + 1; print("FAIL: " .. msg) end
end

-- The game's side: friends, Battle.net, guild, and what declining does.
local friends = { { name = "Pal", guid = "Player-1-PAL" } }
C_FriendList = {
  IsFriend = function(guid) for _, f in ipairs(friends) do if f.guid == guid then return true end end return false end,
  GetNumFriends = function() return #friends end,
  GetFriendInfoByIndex = function(i) return friends[i] end,
}
C_BattleNet = {
  GetAccountInfoByGUID = function(guid) if guid == "Player-1-BNET" then return { isFriend = true } end end,
  GetFriendNumGameAccounts = function() return 1 end,
  GetFriendGameAccountInfo = function() return { characterName = "Bnetty" } end,
}
BNGetNumFriends = function() return 1 end
IsGuildMember = function(guid) return guid == "Player-1-GUILDIE" end
local declined = { group = 0, guild = 0 }
local hidden = {}
DeclineGroup = function() declined.group = declined.group + 1 end
DeclineGuild = function() declined.guild = declined.guild + 1 end
StaticPopup_Hide = function(which) hidden[#hidden + 1] = which end

local ns = H.load("Crewlog", { "Util.lua", "Sign.lua", "Store.lua", "Harvest.lua", "Collector.lua", "Runs.lua", "GuideData.lua", "Guides.lua", "Live.lua", "Crew.lua", "Next.lua", "Tooltips.lua", "Way.lua", "Vendor.lua", "Givers.lua", "Loot.lua", "Focus.lua", "Pins.lua", "Invites.lua", "Route.lua", "Arrow.lua", "UI.lua", "Bar.lua", "Core.lua" })
Crewlog_Inbox = { journals = { { title = "Tuesday crew", toons = { { guid = "Player-1-CREW", name = "Crewie", quests = {} } } } } }
H.fire("ADDON_LOADED", "Crewlog")
H.fire("PLAYER_LOGIN")
local I = ns.Invites
local db = CrewlogDB
local function last() return H.chat[#H.chat] or "" end

-- Crewlog says hello as the game loads: version, crew, and how to reach it.
check(#H.chat == 1 and last():find("loaded · 1 journal, 1 crewmate · crew data", 1, true) and last():find("/cl help", 1, true),
  "one chat line on load: what's running, your crew, and /cl help")
local function groupInvite(name, guid) H.fire("PARTY_INVITE_REQUEST", name, false, false, false, true, false, guid, false) end

-- Off to start: nothing declined, nothing remembered about whispers.
groupInvite("Stranger", "Player-1-STRANGER")
check(declined.group == 0, "off to start: a stranger's group invite reaches you")
H.fire("CHAT_MSG_WHISPER", "hi", "Whisperer", "", "", "", "", 0, 0, "", 0, 1, "Player-1-WHISP")
check(db.whispers == nil, "off: whispers aren't remembered")

SlashCmdList.CREWLOG("invites")
check(I.on() and last():find("only friends, your guild, your crew", 1, true), "/cl invites turns it on and says what it does")

-- People you know get through.
for _, who in ipairs({ { "Pal", "Player-1-PAL", "friend" }, { "Pal-Realm", nil, "friend" }, { "Bnetty", "Player-1-BNET", "Battle.net friend" },
    { "Guildie", "Player-1-GUILDIE", "guild" }, { "Crewie", "Player-1-CREW", "crew" } }) do
  check(I.knows(who[1], who[2]) == who[3], who[1] .. " counts as " .. who[3])
  groupInvite(who[1], who[2])
end
check(declined.group == 0, "friends, Battle.net friends, guild and crew can invite you")

-- A stranger's group invite is declined, the popup closed, and chat says so.
groupInvite("Stranger", "Player-1-STRANGER")
check(declined.group == 1 and hidden[#hidden] == "PARTY_INVITE", "a stranger's group invite is declined and its popup closed")
check(last():find("declined a group invite from Stranger", 1, true), "chat says whose invite was declined")

-- Forever's group invite has no GUID where the retail one has it (false there): no error, decided by name.
IsGuildMember = function(guid) assert(type(guid) == "string", "Usage: IsGuildMember(guid or \"unitToken\")") return guid == "Player-1-GUILDIE" end
H.fire("PARTY_INVITE_REQUEST", "Pal", false, false, false, false, false, false, false)
check(declined.group == 1, "an invite with false where the GUID would be: a friend by name gets through, no error")
H.fire("PARTY_INVITE_REQUEST", "Stranger2", false, false, false, false, false, false, false)
check(declined.group == 2, "... and a stranger by name is declined")
H.fire("PARTY_INVITE_REQUEST", "Guildie", false, "Player-1-GUILDIE")
check(declined.group == 2, "a GUID anywhere in the invite is found (a guildmate gets through)")
IsGuildMember = function() error("boom") end
H.fire("PARTY_INVITE_REQUEST", "Odd", "Player-1-ODD")
check(declined.group == 3, "a game check that errors counts as no, without breaking the invite")
declined.group = 1

-- The Group Finder: listed yourself, or applied to a group, and strangers' invites get through (and for a few minutes after).
local listed, apps = false, {}
C_LFGList = { HasActiveEntryInfo = function() return listed end, GetApplications = function() return apps end }
listed = true
groupInvite("Leader", "Player-1-LEADER")
check(declined.group == 1, "listed in the Group Finder: a stranger's group invite gets through")
listed, apps = false, { 42 }
groupInvite("Leader2", "Player-1-LEADER2")
check(declined.group == 1, "applied to a group there: its leader's invite gets through")
apps = {}
st.time = st.time + 4 * 60
groupInvite("Leader3", "Player-1-LEADER3")
check(declined.group == 1, "... and a few minutes after the listing ends")
H.fire("GUILD_INVITE_REQUEST", "Recruiter0", "Some Guild")
check(declined.guild == 1, "the Group Finder doesn't open the door to guild invites")
declined.guild = 0
st.time = st.time + 6 * 60
groupInvite("Stranger", "Player-1-STRANGER")
check(declined.group == 2, "Group Finder long done: strangers are declined again")
declined.group = 1
C_LFGList = nil

-- Whisper partners, both ways, for 90 minutes: across a reload too (kept in the saved data).
H.fire("CHAT_MSG_WHISPER", "hi", "Whisperer", "", "", "", "", 0, 0, "", 0, 1, "Player-1-WHISP")
H.fire("CHAT_MSG_WHISPER_INFORM", "lfg?", "Asked-Realm", "", "", "", "", 0, 0, "", 0, 2, "Player-1-ASKED")
check(I.knows("Whisperer", "Player-1-WHISP") == "whispered" and I.knows("Asked", nil) == "whispered", "who whispered you, and whom you whispered, count")
groupInvite("Whisperer", "Player-1-WHISP")
check(declined.group == 1, "someone you whispered with can invite you")
st.time = st.time + 91 * 60
groupInvite("Whisperer", "Player-1-WHISP")
check(declined.group == 2 and db.whispers["Player-1-WHISP"] == nil, "after 90 minutes a whisper partner is a stranger again, and forgotten")

-- Guild invites carry only a name: friends by name get through, strangers are declined.
H.fire("GUILD_INVITE_REQUEST", "Pal", "Friends Forever")
check(declined.guild == 0, "a friend's guild invite reaches you")
H.fire("GUILD_INVITE_REQUEST", "Recruiter", "Spam Guild")
check(declined.guild == 1 and hidden[#hidden] == "GUILD_INVITE" and last():find("declined a guild invite from Recruiter", 1, true),
  "a stranger's guild invite is declined")

-- Turning it off lets everyone through again and forgets the whispers.
SlashCmdList.CREWLOG("status")
check(table.concat(H.chat, "\n"):find("invites only from people you know on", 1, true), "/cl status shows it")
local items = {}
for _, it in ipairs(ns.UI.MenuItems()) do items[it.text] = it end
items["Invites only from people I know"].run()
check(not I.on() and db.whispers == nil, "the menu turns it off, and nothing about whispers is kept")
groupInvite("Stranger", "Player-1-STRANGER")
check(declined.group == 2, "off again: a stranger's invite reaches you")

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end

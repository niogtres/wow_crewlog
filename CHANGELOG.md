# Changelog

What changed in the Crewlog app and addon, newest first.

## 0.9.45 — 2027-01-02
- App and addon: a toon you delete on the website stays deleted: the addon forgets it at your next login, unless you play it again, and then it comes back by itself.
- App and addon: the quest tracker's zone focus leaves out fewer quests: besides the game's own map, it knows from Crewlog's quest data where each quest's objectives and turn-in are, looks again a few seconds after you arrive, and says in chat which quests it added or untracked, and which quests filed under the zone it left out and why.
- Addon: crewmate colours and markers over crewmates are gone; if markers had turned friendly nameplates on, they go back off.

## 0.9.44 — 2027-01-01
- Addon: the guides also see the First Aid recipes you know, and the Linen, Wool, Silk, Mageweave and Runecloth and the Expert First Aid book you carry.

## 0.9.43 — 2026-12-31
- App and addon: the website’s guides tick off by themselves what your game data shows: the recipes you know (open your Cooking window once so the addon sees them all) and the fishing pole, baubles, cheese, eggs and clam meat you carry.

## 0.9.42 — 2026-12-30
- Addon: going into a dungeon or raid with enemy nameplates off, one line in chat reminds you to turn them on (V), so the run log sees what you kill. `/cl plates` turns the reminder off.

## 0.9.41 — 2026-12-30
- Addon: no more "Crewlog has been blocked from an action only available to the Blizzard UI" window. Dungeon runs now note deaths and kills from your group and from the mobs you see (nameplate or target).

## 0.9.40 — 2026-12-30
- App and addon: a fuller log of dungeon and raid runs, for a report after each run later on: who's in the group, what dies, who of you dies, the boss fights, what drops to whom and who rolled what, and the gold and xp you go in and come out with. Nothing shows it yet.

## 0.9.39 — 2026-12-20
- Addon: notes when you go into and come out of a dungeon or raid, and the bosses killed there, for a later look at how long a run takes. Nothing shows it yet.

## 0.9.38 — 2026-12-14
- Addon: the quest tracker's zone focus leaves out a quest the log files under the zone when its work is elsewhere (Deepmoss Spider Eggs under the Barrens, its eggs in Stonetalon); /cl focus why says so.

## 0.9.37 — 2026-12-13
- Addon: the quest tracker's zone focus counts only quests pinned on the zone's own map (or filed under the zone in your log); /cl focus why lists which quests count and why.

## 0.9.36 — 2026-12-12
- Addon: safer loot rolls have their own roll window: one row per item with big Greed and Pass buttons, and Need only with Shift held (it takes the place of the game's Need/Greed/Pass windows while it's on).
- Addon: the quest tracker's zone focus goes by the quests on the zone's map, not the world map you last looked at.

## 0.9.35 — 2026-12-09
- Addon: the hotbar, route and arrow start again (0.9.34 stopped them when bag pins couldn't read the bag window); each feature now starts on its own, so one that breaks leaves the rest working.

## 0.9.34 — 2026-12-09
- Addon: bag pins (/cl pins, off unless you turn it on): Alt-click an item in your bags to pin it to its slot, and after Clean Up Bags it goes back there.

## 0.9.33 — 2026-12-09
- Addon: safer loot rolls (/cl loot, off unless you turn it on): big Greed and Pass buttons under each roll, and Need only while you hold Shift.
- Addon: the quest tracker can show just the zone you're in (/cl focus): this zone's quests tracked, the rest untracked; /cl autofocus does it each time you come into a zone.

## 0.9.32 — 2026-12-08
- Addon: your toon's professions are saved once the game has loaded them, so they reach the website; /cl debug shows the professions the addon reads.

## 0.9.31 — 2026-12-08
- App and addon: the quests a quest giver offers your toon travel with each sync, so the website learns what the game really gives each class and race.

## 0.9.30 — 2026-12-08
- App and addon: your toon's professions and their ranks travel with each sync.

## 0.9.29 — 2026-12-08
- No changes to the app or the addon in this version.

## 0.9.28 — 2026-12-07
- Addon: invites only from people you know lets group invites through while you use the Group Finder (listed there, or applied to a group, and five minutes after).

## 0.9.27 — 2026-12-07
- Addon: no more Lua errors in dungeons: where the game keeps a player's name or ID hidden, Crewlog treats it as unknown (no marker over that player).

## 0.9.26 — 2026-12-05
- Addon: Crewlog says hello in chat as the game loads: its version, your journals and crewmates, how fresh your crew data is, and /cl help. After a sync it says the sync went through.
- Addon: the hotbar can hold Invites only from people I know; the button is lit while it's on.

## 0.9.25 — 2026-12-05
- Addon: invites only from people you know works with WoW: Forever's group invites (no more Lua error when someone invites you).

## 0.9.24 — 2026-12-05
- Addon: invites only from people you know (compass menu, or /cl invites): group and guild invites from anyone but your friends, Battle.net friends, guild, journal crew and people you whispered with in the last 90 minutes are declined, and chat says whose. Off unless you turn it on.

## 0.9.23 — 2026-12-01
- Addon: after a sync that sent updates, the Sync button (the compass, and the hotbar's) glows for a few seconds: one more sync brings your crew's news back. The compass tooltip says so until it's in.

## 0.9.22 — 2026-12-01
- Addon: the hotbar's buttons are actions only, now with Sort quest tracker by route; settings stay in the compass menu.

## 0.9.21 — 2026-11-30
- Addon: the Crewlog hotbar (compass menu → Hotbar, or /cl bar): a small bar with Sync now and three buttons you choose, like the Crew window, Next up, the next route stop or one of the helpers on and off. Right-click a button to choose; drag the bar anywhere. Off unless you turn it on.

## 0.9.20 — 2026-11-30
- Website and addon: a suggested route also picks up the quests its own turn-ins open, right after handing those in, so it carries on where a quest chain goes on (with Pick-ups along the way on).

## 0.9.19 — 2026-11-30
- Addon: the compass menu has a Crew submenu: crew on quest tooltips, uploading your crew's progress, and crewmate colours and markers. The window is Crew window, and the addon says crew for your people and group for whoever you're grouped with.

## 0.9.18 — 2026-11-30
- Addon: your crew's progress says how fresh it is: a party member who has gone quiet shows "last seen 3 min ago" instead of live, synced progress shows how old it is, and so does the note when a turn-in waits for a crewmate.
- Addon: every entry in the compass menu explains itself when you point at it.
- Addon: Crew on quest tooltips can be switched off in the compass menu (/cl tips).
- Addon: the arrow has a × to hide it, only takes clicks on itself and its buttons, and its text is easier to read over bright ground. The route moves on as you reach its stops, arrow or not.
- Addon: route lines get thinner from one leg to the next, so they're easy to tell apart without relying on colour.
- Addon: "Only tell me when something needs me" (/cl quiet) keeps chat at vendors and quest givers to what you have to act on. /cl help lists the commands; /cl status shows the settings.
- Addon: the crew window keeps up as you accept, finish and hand in quests, and remembers where you put it.
- App: the Status window shows what's really going on: a ✓ only when syncing works, otherwise what went wrong in plain words and a button to fix it. It updates while it's open and shows the code to check while you link Discord.
- App: the windows follow Windows display scaling, dark mode and high-contrast themes, and work from the keyboard.
- App: a click on the tray icon opens Crewlog; logs, the WoW folder and the server address are under Troubleshooting in the tray menu.
- App: only WoW: Forever is picked up by itself; when it finds another World of Warcraft instead, it says so.
- App: the Journals window has an Open journal button.

## 0.9.17 — 2026-11-30
- Addon: where the route on the map takes the same road there and back, that stretch shows both legs' colours in turn instead of one hiding the other.

## 0.9.16 — 2026-11-30
- Addon: member colours and markers over party sit in a Party submenu of the compass menu.
- App: "Open journals on the website" in the Journals window goes to your journals.

## 0.9.15 — 2026-11-30
- Addon: At quest givers in the compass menu can accept the quests a quest giver offers you and turn in finished ones, and says in chat what it did. A turn-in waits while a crewmate on the same quest isn't done yet, so your crew stays in step: Crewlog says who you're waiting for, and Complete is yours to click. Group, PvP, escort and shared quests, low-level ones nobody in your crew has, hand-ins that cost gold or items, and a choice of rewards stay yours. Both are off unless you turn them on (also /cl accept and /cl turnin); hold Shift as you talk to a quest giver to do it yourself.

## 0.9.14 — 2026-11-30
- Addon: At vendors in the compass menu can sell your grey items and repair your gear with your own gold as you open a vendor, and says in chat what it did. Both are off unless you turn them on (also /cl junk and /cl repair); hold Shift as you open a vendor to do it yourself.
- Addon: the compass tooltip's Crew and the crew lines on quest tooltips show only the toons in the journals of the toon you're playing.

## 0.9.13 — 2026-11-29
- Addon: "Sort quest tracker by route" puts the next stop's quests at the top of the tracker, instead of at the bottom.

## 0.9.12 — 2026-11-29
- Addon: a little more room around the arrow's < and > buttons.

## 0.9.11 — 2026-11-29
- Addon: the arrow's < and > are round buttons, a gold ring on a dark face, easy to see on light ground too.
- Addon: "Sort quest tracker by route" sorts the tracker each time you pick it, instead of being a setting. It also watches the quests in your log for the route's next three stops and puts them at the top, so they're in view even when the tracker can't fit everything.

## 0.9.10 — 2026-11-29
- Addon: the arrow's < and > sit at either end of the line under it (2 of 7 · 900 yd), clear of the arrow as it turns.

## 0.9.9 — 2026-11-29
- Addon: the world map has a route bar in its bottom-left corner: pick which route to show, step through its stops with < and >, see where you are (2 of 7), or clear it.
- Addon: the compass menu's Route on map is tidier: the routes to pick under Show, the arrow and the tracker sorting under Options with checkmarks, then Clear route. "Next 3 stops" is gone; < and > on the arrow or the map's bar step through the stops.
- Addon: the arrow's < and > sit right beside it, and under the stop's name it shows how far along the route you are (2 of 7) with the distance.

## 0.9.8 — 2026-11-29
- App and addon: "Sort quest tracker by route" in the compass menu's Route on map lists your watched quests in the order the route gets to them, starting at the arrow's stop, and follows along as you go. Off unless you turn it on.

## 0.9.7 — 2026-11-29
- Addon: the three stops drawn on the map move along with the arrow: the stop it points to is always the green one, with the next two in blue and grey.
- Addon: the route's lines stay on top of the map's own shading and markers instead of fading under them.
- Addon: the arrow to the next stop is a plain arrowhead in the colour of its stop.

## 0.9.6 — 2026-11-29
- Addon: the arrow to the next stop has a < and a > beside it to step back and forth through the route's stops; its tooltip follows the stop it points to.

## 0.9.5 — 2026-11-29
- Addon: opening the world map with a route picked no longer shows a script error, and the route's stops show their tasks when you hover them.

## 0.9.4 — 2026-11-28
- Addon: the route on the in-game map shows three stops at a time, each with the way there along the ground: green to the next stop, blue to the one after, grey to the third. "Next 3 stops" in the compass menu's Route on map brings up the three after them.
- Addon: an arrow on screen points to the route's next stop, with its name and distance in yards. Reach the stop and it moves on to the next; after the third the next three come up by themselves. Drag it where you like it, right-click to skip a stop, or turn it off with "Arrow to the next stop" in the same menu.

## 0.9.3 — 2026-11-28
- Addon: the route's numbered stops are drawn in the map's topmost pin layer, above the game's quest markers, also after zooming and panning.

## 0.9.2 — 2026-11-28
- Addon: the route on the in-game map is drawn darker, a deep amber line on a black edge, and its numbered stops now really sit above the game's own quest markers.

## 0.9.1 — 2026-11-28
- App and addon: the route on the in-game map follows the ground like the website's, around cliffs, mountains and water, with flights as straight lines; its numbered stops sit on top of every other map marker.
- App: the in-game data (your own route, Next up, the crew) stays fresh while you play: the app rewrites it as soon as anything changes on the website and at least every 10 minutes, so a /reload always picks up close-to-current data.

## 0.9.0 — 2026-11-28
- Website and addon: one crewmate can sync for the group. While you're grouped, a journal crewmate's sync can also carry your toon's current quests, progress, turn-ins, level and position to the website, so it stays up to date without everyone clicking the compass. Both sides opt in: you allow it in your toon's settings on the website, and the crewmate turns on "Upload my party's progress" in the compass menu (or /cl relay). Your addon signs what it shares with a key only your PC and the website know, so nothing can be changed or made up on the way, and only crewmates in a journal you share can carry it. The website shows it as "synced … via <name>", and your own next sync replaces it.
- Addon: party members' addons now also share where each of you stands and the quests you turned in this session.

## 0.8.19 — 2026-11-26
- Website and addon: Get in step. For each toon, the few things to do on your own so you're on the same quests as most of your crew: hand in or finish an earlier part of a chain, pick a quest up, or reach a level. On the journal page and the toon page, and in game first on the Next up tab, where each one ticks off as soon as you've done it. The minimap button's tooltip says how many are left.
- Website and addon: quests that share a name along a chain show which part they are, like Arugal's Folly (part 2), so crewmates on different steps no longer look like they're on the same quest.
- Website and addon: a quest that several NPCs can give or take (a class quest any trainer hands out) points to one of your own faction, not to Thunder Bluff for a dwarf.

## 0.8.18 — 2026-11-25
- Addon: party sync only counts messages from the members of your group, each about themselves.
- App and addon: toon names and quest titles from other players are shown as plain text, game colour and picture codes included.
- App: Unlink in the tray menu now cuts the PC off on the website too. The app only opens pages on the Crewlog website, and checks the installer it downloads before running it.

## 0.8.17 — 2026-11-25
- The app tells the website which app and addon versions your PC has whenever it runs, so Linked PCs is right while WoW is closed. It adds no extra traffic: the versions ride along on the call the app already makes for your crew.

## 0.8.16 — 2026-11-25
- No changes to the app or the addon in this version.

## 0.8.15 — 2026-11-25
- Addon: The route map starts where your toon stands again. The addon noted your position only at the moment the game saved, when the game often can't tell any more, so the website never got one. It now notes it as you play (every 20 seconds and when you change zone) and keeps the last one when you log out or sync. Inside a dungeon it keeps none.

## 0.8.14 — 2026-11-25
- Addon: Your own route in the game: click the compass by the minimap → Route on map → Just me. It's the route from your toon's page on the website: your current quests, and quests to pick up along the way if you want them. Your journals' routes are still there below it.
- Addon: `/cl next` follows each toon's own settings (order, and whether grey and red quests are left out).

## 0.8.13 — 2026-11-25
- App and addon: The Windows app and the addon stay open source on GitHub (GPL-3.0), now in a repository of their own; the website's code is no longer published there. Nothing changes for you: updates arrive as before.

## 0.8.12 — 2026-11-25
- No changes to the app or the addon in this version.

## 0.8.11 — 2026-11-24
- Website and addon (route): Quests in a capital (Undercity, Orgrimmar, Thunder Bluff…) are no longer stops on the zone around it, where Undercity's NPCs ended up in Tirisfal's lake. A city is its own zone: its quests show under "Also in Undercity", and you get its route by picking the city.

## 0.8.10 — 2026-11-24
- Addon: Route on map lists only the journals the toon you're playing is in.
- Addon: Route stops in a capital beyond the zone's map (Ug'thok in the north of Orgrimmar on Durotar's route) no longer fall off the map: they sit at its edge, show on the city's own map in game, and their /way points into the city.

## 0.8.9 — 2026-11-24
- Addon: Your journal's route in the game: click the compass by the minimap → Route on map, and pick a journal. Its stops show as numbered gold markers joined by a line on that zone's world map; hover one to see what to do there and for whom. Pick it again, or Clear route, to take it off.

## 0.8.8 — 2026-11-24
- App: Windows 11 can hide Crewlog's tray icon (with no ^ to find it under). The status window now spots that and offers a "Show icon" button that puts it by the clock.
- App: The status window's text no longer gets cut off when Windows display scaling is above 100 %.

## 0.8.7 — 2026-11-24
- Website and addon: Click any coordinates on the website to copy a /way command, then paste it in the game's chat. With TomTom or a similar addon you get their waypoint; without one, Crewlog drops the game's own map pin and tracks it (/cl way works either way).

## 0.8.6 — 2026-11-24
- The addon notes where you stand when the game saves (every sync and logout), so the website's route map can start from your crew's position.

## 0.8.5 — 2026-11-24
- App: Crewlog has moved to https://crewlog.dk. The app switches to the new address by itself; if yours stopped syncing, download Crewlog-Setup.exe from crewlog.dk and run it over the old one (your settings and link stay).

## 0.8.4 — 2026-11-24
- No changes to the app or the addon in this version.

## 0.8.3 — 2026-11-24
- App: The installer's welcome splash says what Crewlog is for: group questing, made easy.

## 0.8.2 — 2026-11-24
- Addon: /cl status shows how party sync is doing: messages sent, how many came back from the server, how many arrived from the others, and any the game refused. Helps when a party member doesn't show up live.

## 0.8.1 — 2026-11-23
- Addon: Clicking the compass by the minimap opens a menu: Sync now, Crew, Next up, Member colours, Markers over party, Hide minimap button. Shift-click still syncs right away, right-click opens your crew.
- Website and addon: Next up leaves out quests far above your level and ranks a little-too-hard ones lower. Each suggestion's giver and reasons sit on their own lines.
- Addon: The crew window shows which tab you're on.

## 0.8.0 — 2026-11-23
- Addon: In game, the command is now /cl (or /crewlog): /cl opens the crew window, /cl next what to pick up next.
- Addon: Next up in game: the crew window has a "Next up" tab with the best quests to pick up where you are, who gives them and why they're worth it. Quests you've picked up or finished since are ticked off right away. Below it, quests your journal crew can pick up together.
- Addon: Quest tooltips show your crew: who else is on the quest and how far they are (party members live), and who has already done it.

## 0.7.0 — 2026-11-23
- App and addon: Under the hood: tidied up everything left over from the project's first working name.
- App: Fixed: "Check for updates" could fail with "failed its checksum" because a cache in front of the website handed out the previous addon download.

## 0.6.5 — 2026-11-23
- App: Your journal crew in game stays fresh: the app fetches what everyone is on every 2 minutes while WoW is running (every 15 minutes otherwise), so /reload shows the latest without you syncing first.

## 0.6.4 — 2026-11-23
- App: Updates arrive sooner: Crewlog looks for a new version every 30 minutes (was every 6 hours).

## 0.6.3 — 2026-11-23
- App: A clearer compass by the clock: a simple bright gold star that stays sharp at small sizes, on dark and light taskbars.

## 0.6.2 — 2026-11-23
- App: Point at the compass by the clock to see the Crewlog version and what it's doing.

## 0.6.1 — 2026-11-23
- App: A status window says Crewlog is running and what's left to do (find WoW, install the addon, link Discord), with a button for each. It opens after installing and whenever you start Crewlog yourself, and stays until you click "Got it". Starting with Windows stays quiet.
- App: Starting Crewlog while it's already running brings up that window instead of doing nothing. Double-click the compass by the clock (or Status… in its menu) to open it any time.
- App: Fixed: some messages from the tray app could come from the wrong thread.

## 0.6.0 — 2026-11-23
- App: Crewlog now comes with an installer, Crewlog-Setup.exe. It installs for your Windows user (no admin rights needed), adds a Start menu shortcut, starts with Windows (switch that off in the tray menu) and uninstalls from Windows' app list.
- App: Updates install themselves in the background: the app downloads only what changed and restarts in a second; the addon updates too (/reload in game to load it). No more update prompts.
- App: Already using Crewlog? Your copy moves itself into the installer on its next update. Your settings and link stay.

## 0.5.0 — 2026-11-23
- Addon: Live party sync: party members who also run Crewlog see each other's quest log and progress within seconds, without anyone reloading. Shared quests show in gold in the crew window (/cl).
- Addon: Optional member colours: type /cl colors to give every party member their own colour (the same for everyone in the group). Off by default; class colours otherwise.
- Addon: Optional markers: type /cl markers to put a small compass over party members who run Crewlog. Off by default. It switches on friendly nameplates and puts that setting back when you turn markers off.

## 0.4.0 — 2026-11-23
- Addon: In game: /cl opens the crew window, /cl status shows the sync status.

## 0.3.0 — 2026-11-23
- Addon: In game: right-click the compass to see what your journal crew is on, with the quests you share in gold.
- App: Journals… in the tray menu, to tick which toons go in which journal.

## 0.2.2 — 2026-11-23
- Addon: Quest objectives show their names (for example "Scorpid Worker Tail 4/10"), not just numbers.
- The app and the addon update themselves from the website.

## 0.2.1 — 2026-11-23
- Addon: A compass button by the minimap syncs with one click; shift-click skips the question. Never during combat.

## 0.2.0 — 2026-11-23
- App and addon: First version: the addon records your quests, the Windows app uploads them, and the website shows your current quests and what to do next.

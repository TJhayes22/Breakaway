# Lobby and joining matches: the plan

Status 2026-12-22: **stage 1 built 2026-12-22, waiting for the user's playtest.**

## 1. The user's direction
- Main reference: **Ragdoll Soccer** (Roblox). You join and land right away in a quick play server, in a lobby with a big window onto the pitch.
- A **PLAY** button, bottom middle: quick play, switch servers, practice server (just you, can invite friends), ranked modes and so on.
- Other buttons: character customization and more.
- Getting into a match: walk to a spot, **or** press Play and "Jump in now".
- Matches can start at 1v1.
- Friends can join each other's servers and queue together. Same team is likely, not guaranteed.

## 2. What the research found
From third-party guides, not from playing it, so treat it as likely rather than certain:
- Modes the guides agree on: Practice (guided lessons and free play), 4v4 Quickplay, Clubs (make a named club, invite friends, play 4v4), and 8v8 Pro (referee, set pieces, VAR, offside).
- No guide mentioned a mode called ranked. One listed public servers at 8 players. One mentioned a 49 Robux pass for private pro servers.
- They didn't describe the lobby or its buttons; that part comes from the user.
- Sources: [theclick.gg clubs guide](https://www.theclick.gg/ragdoll-soccer-clubs-mode/), [ragdollsoccer.com](https://ragdollsoccer.com/roblox/), [newgame.co.jp modes guide](https://newgame.co.jp/metaverse/en/roblox/106931373443671/ragdoll-soccer/guide/), [robloxdatabase.com](https://robloxdatabase.com/games/ragdoll-soccer/), [allthings.how starter guide](https://allthings.how/roblox-ragdoll-soccer-starter-guide-controls-and-shooting/)

## 3. Structure: one place, lobby and rink together
This replaces the earlier idea of a separate lobby place.
- Every public server is a quick play server: one rink, one lobby looking down on it.
- No loading screen between lobby and ice, and people waiting watch a real game.
- Practice servers are private copies of the same place, so there is only one place to maintain.
- Cost: lobby characters share a server with the match. A small server size keeps that light. Measure it in stage 1.

## 4. How it works for a player
1. Join: you stand in the lobby as a normal third-person character. PLAY is at the bottom.
2. Stand on the glowing JUMP IN spot on the floor in front of the window, or press PLAY > Jump in.
   Either one opens the spot picker: choose a team and a position (C, LD, RD), then JUMP IN. A 3 second countdown follows.
3. You're on the ice in first person, in the spot you picked.
   - Nobody else playing: free skate with a puck until a second player comes, then the match starts.
   - Match running: you join it.
   - The ice can't be full: a server holds 6 and so does the ice (L2).
4. "Leave ice" brings you back to the lobby at any time.
5. After a match, players on the ice stay for the next one.

**Teams:** you pick your own, but can't join the team that already has more players. When sizes allow it, friends and Roblox party members go on the same team. If the teams end up two apart, the last to join moves over at the next faceoff.

## 5. The lobby room
- An upstairs viewing room behind the benches' side (-Z), above the snack bar, with one long window. It sees the whole rink over the glass.
- Same Puddle Creek community rink style. Stage 1 is a plain room; the look gets its own stage.

## 6. The PLAY menu
| Button | Does | Stage |
|---|---|---|
| Quick play | Jump in here | 2 |
| Switch server | Moves you to another public server with open spots | 4 |
| Practice | Private rink: you, and friends you invite | 4 |
| Ranked | Not shown until it exists | later |

Side buttons: Customize (the jersey name and number panel we already have), Controls (needed now that the debug overlay is gone). Shop, stats and settings appear when they exist.

## 7. Stages (each one approved before the next)
1. **Lobby and ice in one server.** Joining gives a lobby character, not a skater. Plain room with the window, a join spot, a simple Jump in and Leave ice button. HUD, camera, replay and sounds switch between lobby and ice.
2. **The menu.** PLAY, Customize, Controls, and who's playing.
3. **The room's look.**
4. **Servers.** Server size, switch server, practice servers, invites.
5. **Friends and team balance.**

Later, each with its own plan: XP and currency, shop and cosmetics, ranked, clubs, daily challenges.

## 8. Technical notes and risks
- `PlayerSetup` builds a skater for everyone who joins. That moves to "when you go on the ice". `CharacterAutoLoads` is off today, so the lobby character is spawned by us.
- `MatchServer` already starts at one skater per team, calls the match off when a team empties, and takes joiners mid-match, so the match flow barely changes.
- **Gravity is 32.7** (Roblox's normal is 196), set for the hockey. Lobby characters would jump and fall in slow motion, so they need their own extra pull. To solve in stage 1.
- **Server Authority** covers the whole place. Roblox's normal characters are supported, but Tools aren't fully, so no Tool items in the lobby.
- Spectators' clients shouldn't predict the puck and skaters, only show the server's version. Check in stage 1.
- `CameraController` takes over the camera and must give it back when you leave the ice.
- Private servers use `TeleportAsync` with a `ReservedServerId`. Roblox can now test teleports in Studio.
- Still to check before stage 4: how an invited friend lands in a private practice server, and how to find a server with open spots (likely servers posting their player counts to a MemoryStore).
- Max players: set to 6 on the live game 2026-12-23 (§15).
- Ranked needs enough players online to fill fair matches, so it comes after the game has a crowd.

## 9. Answers (2026-12-22)
- **L1:** your own Roblox avatar in the lobby. Opening Customize shows your in-game hockey player in a default grey jersey (stage 2).
- **L2:** 6 players per server (3v3), so everyone always fits on the ice.
- **L3:** join a running match right away, after a 3 second countdown, and never land in someone's way.
- **L4:** upstairs, centered above the team benches.

## 10. Stage 1 as built (2026-12-22)
- `ServerStorage.LobbyBuilder` builds `Workspace.Lobby` and cuts the window into the arena wall. Run it again after `ArenaBuilder`.
- `PlayerSetup` swaps the lobby character for a skater and back. Player attributes: `OnIce`, and `JoinAt`, `JoinTeam`, `JoinPosition` while counting down. Remotes: `JoinIce(team, position)` and `LeaveIce`. The server decides everything; the client only asks.
- The join spot is `Lobby.JoinZone`, a glowing circle in front of the middle pane (the user asked for it instead of a door). It's 16 studs wide. Stepping in opens the picker, stepping out closes it; closed with X, it stays closed until you step in again. The countdown only stops with CANCEL.
- Window pieces each end at their own depth. The first version shared surfaces with the wall trim and stripe, which flickered.
- `LobbyController` draws JUMP IN / CANCEL, the countdown, the fade to black, and L to go back.
- `SkaterFactory.clearSpot` picks a landing spot 10 studs clear of every skater and the puck, and of where they'll be in the next second.
- In the lobby: only the score strip shows, no replays, quieter horn and crowd, no goal song.
- Tested in Studio with bots: button, cancel, floor spot (stepping in, out and back), L, joining a running match with the usual spots blocked, a goal seen from the lobby, dying, falling out, jersey panel, 60 fps in both places.
- Not tested: two real players, a live server, touch screens, and how much a watching client's prediction costs on a weak device.
- The place still allows 60 players; it has to be set to 6 in the game's settings (stage 4).

## 11. Spot picker and puck drop (2026-12-22, asked for by the user)
- **Picker** (`SpotPicker`): a small rink from above with six buttons where players line up. Taken spots show who has them. `ReplicatedStorage.TeamSlots` holds the rules for client and server: one skater per spot, and you can't join the team with more players. A spot is held for you during the countdown.
- **Positions:** skater attribute `Position`. The center takes faceoffs; without one, LD then RD steps in (`TakesFaceoff`). They only decide where you line up. To change, go back to the lobby and pick again.
- **Puck drop:** replaces the 3-2-1 countdown (Q38). Everyone lines up frozen with sticks free, the puck hangs 3.5 studs over the dot for a random 1.2-2.2 s (1.5 s longer at the start of a match), then falls in 0.45 s. Play and the clock start when it lands. It runs in the simulation, so everyone sees it land on the same step. Settings: `Config.Match`.
- Shootout attempts keep their countdown.
- Tested with bots: taken spots, uneven teams, bad requests, cancel, faceoffs with and without a center, faceoff after a goal. Not tested: two real players in a faceoff, or with lag.

## 12. Stage 2 as built (2026-12-22)
- Lobby buttons: PLAY in the middle, CUSTOMIZE and CONTROLS beside it. `Screens` keeps one screen open at a time; `Ui` holds the shared building blocks.
- **PLAY** (`PlayScreen`): "Jump in now" opens the spot picker. Switch server and Practice are listed as coming soon (stage 4). The right side shows the score, both teams by position, and who's in the lobby. The floor spot still goes straight to the picker.
- **CUSTOMIZE** (`CustomizeScreen`): your hockey player in the `Plain` grey kit, with name, number and a choice of the two sticks we have. Drag to turn. It's a display-only skater in `workspace.PreviewSkaters`, on your screen only, drawn by the same code as on the ice.
- The stick choice is new: `PlayerProfile` saves it as `stick`, and `SaveLook(name, number, stick)` replaces `SetJersey`. (Since 2026-12-23 the third value is a table: `stick`, `handleTape`, `bladeTape`, `card`.) The J panel (`JerseyPanel`) is gone, so looks are changed in the lobby only.
- **CONTROLS** (`ControlsScreen`): every key. H opens it anywhere; on the ice it frees the mouse and stops your skating input.
- Tested in Studio: every button, typing and saving, the look carrying onto the ice, bad requests refused, the lobby camera coming back, the floor spot over an open PLAY screen, H on the ice.
- Not tested: saving to the real data store (Studio has no access), touch screens, gamepad, small windows, two real players.

## 13. Stage 3: the room's look (approved 2026-12-22)
References: `reference_images/lobby` (Ragdoll Soccer's lobby; not in git). Dark brick and concrete, warm hanging lamps, one neon color and a glowing floor pad per section, with our own hockey pieces.

**Step 1, the room (built):** window room (z -65 to -100: wood floor, steel beams, lamps, ring light, faceoff-dot rug), a concrete arch with plants, and the hall (z -102 to -134: glass roof, concrete floor, ice-blue neon line, printed strip, BREAKAWAY sign). All in `LobbyBuilder`.
- Players start in a row across the rug, facing the window. The Customize stage moved to z -260, clear of the hall.
- The place's lighting is unchanged. The room is darker because its walls and ceiling cast shadows and its materials are dark.
- Text on signs can't be bigger than 100 pixels, so big signs use few pixels per stud.
- Brick's light mortar can't be colored, so a see-through dark skin covers the brick walls.
- Checked in Studio: walking around, Customize, joining the ice, 60 fps in the lobby and on the ice.

**Step 2, the sections (layout agreed 2026-12-22, built one corner at a time in `LobbySections`):** left and right as seen from the start, facing the window. All open areas, no doorways.
| Corner | Section | Does |
|---|---|---|
| Front right | Locker room (purple): six stalls with made-up jerseys, helmets, a rack of plain wooden sticks. **Built** | Pad opens Customize |
| Over the window | Small score board: score, clock, period (`LobbyBoard`); the HUD's score strip only shows on the ice. **Built** | Works right away |
| Back left | Trophies (silver): three glass cases of joke Puddle Creek trophies. **Built** (placeholders) | Decoration |
| Back right | Practice (green): the rink's goal with a shooting tarp, pucks, cones. **Built** | Pad and ice ask if you want to go to a practice rink (since 2026-12-24, §14) |
| Front left | Shop (gold): four sticks in made-up colors, four floating packs (`LobbyPacks`). **Built** (placeholders) | Pad says "Coming soon" |

- Lobby camera: zooms out 16 studs at most, and CameraController keeps it inside the building (Roblox's camera goes through the window and glass roof).
- The stalls are only decoration. The pad does the same as the CUSTOMIZE button.
- Pads are the parts in `Workspace.Lobby.Pads`. LobbyController opens the screen in a pad's `Opens` attribute, once per visit, so closing it while standing there doesn't reopen it.

Left out until they exist: shop, packs, clubs, quests, stats, leaderboards. Later: seasonal decorations, and restyling the menu.

## 14. Stage 4: servers and the practice rink
Order: practice rink on its own private server with invites (built 2026-12-23, user happy, pushed), then switch server, then the tutorial (below). Server size is set to 6 (§15).

**Practice rink, as built** (PLAY > PRACTICE RINK):
- Always its own private server (user, 2026-12-23): you arrive straight on the ice, with no lobby and no countdown. **L** goes back to a public server's lobby. Goes live with the next publish.
- **I** opens Roblox's invite window. The invite carries the rink's id, so a friend who lands on a public server is sent on to the rink. At most 6 on the ice; a 7th is sent to a lobby.
- Skate and shoot freely, no clock, score or faceoffs, even with friends on both teams. The server is a practice rink until it closes.
- 10 pucks in a row along the red line (`Config.Practice.Pucks`; the user may want fewer, or one per player, after trying it).
- **R** drops a puck in front of you. The set never grows: R takes the one untouched the longest, so the row first.
- **T** lines the pucks up again. **G** puts both goalies in or takes them out (they start off).
- No goal horn (user, 2026-12-23). The puck stays in the net until R or T takes it.
- A goalie plays the shot that gets there first; with none, the nearest puck touched in the last 3 s, then the nearest lying around.
- The camera (hold left click) and the landing marker follow the puck you last touched or dropped.

**From the lobby's practice area (2026-12-24):** stepping on the green PRACTICE pad or the little rink behind it asks "Go to your own private rink?" (`PracticeOffer`, in `PlayScreen`). GO TO THE RINK does the same as the button in PLAY, with the same code and server checks. It asks once per visit, closes when you walk away, and doesn't ask while another screen is open, during a countdown or on the way to another server. The ice's zone is the invisible `Workspace.Lobby.Pads.PracticeZone`. Tested in Studio, the trip to the rink included.

**How:** `ServerScriptService.Travel` does the moving: a reserved server with an id we make up (`TeleportOptions.ReservedServerId`), three tries, and a note on screen if it fails (`TravelScreen`). `PlayerSetup` asks it on arrival whether this is a practice server. `ServerScriptService.PracticeRink` clones the extras into `Workspace.PracticePucks`; `Simulation` steps every puck with the same code. A match has only `Workspace.Puck`. Pucks against each other: `Simulation.PuckPuck` (our own, so they can't tip or stack; collision group Puck x Puck is off in the place). Who touched a puck last and when is on the puck (`By`, `Touched`). Screens read `ReplicatedStorage.Practice`.

**Measured (2026-12-23, Studio):** puck work per step on the server 0.12 ms with 10 pucks and one skater, 0.44 ms at worst (six skaters' sticks around them), of 16.7 ms. Skating through them: 60 fps, one 0.15-stud correction in 11 s. Clusters of three on the blade and on the boards: never through the blade or the boards. Not measured: a live server, and six real players.

**Tested in Studio:** lobby to private rink to lobby, arriving on the ice, the keys, and quick play still counting down. **Not tested (needs a published game and a friend):** the invite window and a friend arriving through an invite, a full rink, a failed move. Studio opens the last *saved* place when a test changes servers, so save before testing a move.

## 15. Switch server (built 2026-12-23, waiting for the user's test on the published game)
**PLAY > SWITCH SERVER** opens a list of the other public servers, with **JOIN RANDOM** on top (the user's choice, 2026-12-23).
- Each row: players out of 6, how the match is going, region (NA, SA, EU, ASIA, OCE, ME, AF) and ping. Your own region first, the busiest on top, then the nearest others. Full ones are last, say FULL and can't be joined.
- JOIN RANDOM picks a random server with room in your region, else the nearest one elsewhere, trying up to three. The one you just switched from comes last. Nobody is locked to a region.
- You land in that server's lobby. No other server: "No other servers open right now", and you stay.

**How:** `ServerScriptService.ServerList` keeps one entry per public server in a shared list (`MemoryStoreService` sorted map `PublicServers`): posted every 30 s, or 5 s after a change at the soonest, gone 90 s after the last post or when the server closes. Practice rinks and Roblox private servers never post. Servers on an older version of the game aren't shown. `Travel.toServer` moves the player (`ServerInstanceId`). Screen: `ServersScreen`. Remote: `ReplicatedStorage.Servers` (`ServerScriptService.ServerSwitch`, which sorts and picks). Settings: `Config.Servers`.

**Regions and ping (the user's request, 2026-12-23):** each server posts its `game.ServerRegion`, an airport code; `ServerScriptService.Regions` turns it into an area (an unknown code is shown as is, without a ping). Your region is that of the first server Roblox put you on, and it travels along with your ping there on every move. If that first join was through a friend far away, the guess is wrong until you next join normally. Ping can only be measured on the server you're on, so the list shows an estimate (~): your ping in your own region plus about 1 ms per 77 km. Plain joins are placed by Roblox, which weighs ping; the weights can be changed on the Creator Dashboard (Custom matchmaking). Studio has no region: set the workspace attribute `DevServerRegion` (such as `IAD`) while testing.

**Tested in Studio:** the list (made-up servers around the world), sorting and picking for players from the US, EU, SA and an unknown region, an empty list, full servers, both ways of joining, every kind of failed move (stand-in teleport), the server taking itself off the list, and the practice rink still opening. **Not tested (needs the published game with two servers):** real region codes, how close the ping estimate is, landing in the server you picked, and two real servers seeing each other.

**Server size:** set to 6 in the live settings on 2026-12-23 (was 50), with the user's OK. `Config.Servers.Size` has to match.

## 16. Tutorial for new players: built 2026-12-23, user tested and approved in Studio
**Decided by the user:** a pop-up the first time someone joins; its own mode, separate from the practice rink; the steps below in this order; short text plus glowing markers on the ice, no coach character for now.

**Pop-up:** in the lobby, once your character is there: "New here? Learn the basics in about 2 minutes." PLAY TUTORIAL or SKIP. Shown once: either answer is remembered in `PlayerProfile`. Not shown if the save couldn't be loaded, or while an invite is taking you to a friend's rink (next time in a lobby instead). PLAY also gets a TUTORIAL button, so anyone can do it again.

**The mode:** your own private server, straight on the ice. One player, one puck, no invites, no practice keys, no clock. At the top: the step ("3 of 7"), what to do and its keys, and how far along you are. Every step waits until you've done it, then a short "Nice!" and the next one.

| # | Step | On screen | Done when |
|---|---|---|---|
| 1 | Skate | W to skate, A and D to turn, mouse moves your stick | You've gone through 3 glowing rings, the last ones around a bend |
| 2 | Stop | C to stop hard | You've stopped inside a marked box |
| 3 | Stick | Move the mouse: touch the puck with your blade | You've pushed the puck a few studs, twice |
| 4 | Carry | Keep the puck on your blade | You and the puck are through 4 gates between cones |
| 5 | Pass | No pass button: sweep your stick through the puck | The puck has crossed the target twice |
| 6 | Shoot | Swing faster for a harder shot. Scroll tilts the blade to lift it | A goal in the empty net |
| 7 | Score | Beat the goalie | A goal on an Easy goalie |

Then "You're ready!": JUMP IN (a public lobby, with the spot picker open) or PRACTICE RINK.

**So nobody gets stuck:** R brings the puck back, and it comes back by itself when it's far from the step. After 20 s without progress a second hint shows. After 45 s "N: skip this step" shows. After 6 saves the goalie lets you move on. L leaves for the lobby at any time.

**Left out on purpose** (one line at the end, "H shows all controls"): sprint, carve, jump, looking around, checking.

**How:** the server runs the steps and decides when each is done, from the simulated skater and puck (`ServerScriptService.Tutorial`), and posts them as attributes; `TutorialHud` shows the text and `TutorialMarkers` the glow, only drawn, nothing to bump into. Cones are markers too: the puck goes through them. `Travel` gets a third kind of trip, `PlayerSetup` starts the mode on arrival. Gameplay code doesn't change, except that the server can ask for one goalie at Easy.

**Limits:** keyboard and mouse only, like the game. One server per learner, which Roblox closes when they leave. The numbers (rings, times, target size) are first guesses, to be tuned by watching someone new.

**Building it, each part tested before the next:**
1. The mode with steps 1 to 3, from a TUTORIAL button in PLAY. The user tries it for feel.
2. Steps 4 to 7 and the ending.
3. The pop-up and remembering it, then a look and sound pass.

**Later:** a reward for finishing, once rewards exist. The save remembers who finished, so they can get it afterwards. Counting where people quit (Roblox analytics) would show which step is too hard.

**As built:** all three parts at once (the user tests the whole thing). Steps and positions are in `ReplicatedStorage.TutorialSteps`; windows in `TutorialScreens`. A soft ping marks progress. Every step starts from its own spot, facing what to do, with a short fade to black in between (user's playtest: finding the next spot was confusing). The pop-up shows once to everyone without an answer in their save, so also to people who played before it existed. A "try" on the goalie is a loose puck near the net for 3 s, or one that got away; after 6, N appears.

**Cones (2026-12-24):** the gates you hadn't reached yet were drawn see-through on purpose, and the next gate's cones pulsed. Now every cone is solid. The line between the cones shows the next gate: pulsing green, and blue for the later ones.

**Testing in Studio:** workspace attribute `DevTutorial` = true makes a playtest start in the tutorial, `DevTutorialOffer` = true shows the pop-up (saves don't load in Studio). Remove them afterwards. The buttons move you to a server running the last *saved* place, so save first.

**Not tested yet:** the real move from the TUTORIAL button and pop-up into the tutorial, JUMP IN and PRACTICE RINK at the end, and the saved answer (needs the published game).

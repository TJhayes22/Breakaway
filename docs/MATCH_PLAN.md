# Phase 5: Playable hockey (plan, 2026-11-25)

**Goal (CLAUDE.md §3 and Phase 5):**
- A first playable **3v3 match** with **AI goalies**, on this rink.
- Short, fast matches (3–4 min), quick faceoffs, minimal downtime.
- No penalties, icing or offsides.
- The server is the only authority on the score, the clock and goals.

**Builds on:**
- The rink and goals (Milestone 1).
- Skating and the stick (Milestones 0b and 2).
- Multiplayer (Phase 4): every client simulates every skater.
- The server-driven bot (`BotBrain`), which is the base for the AI goalies.

## 1. What exists today

- **One puck on one rink with two goals.** Nobody keeps score: a puck in the net just sits there.
- **Skaters have no team.** Every body looks the same (a blue box), and everyone spawns at center ice.
- **Bots** can be spawned in Studio and driven by scripted commands (`BotBrain` "Scripted").
- **Body contact** between skaters is Roblox physics (their `Root` boxes collide). There is no checking mechanic.

## 2. Proposal

### 2.1 Teams and the match (server)
- **Two teams, Home and Away,** auto-balanced as players join. Team colors on the skater bodies only: Home blue, Away red. Sticks keep each player's skin (Q41).
- **Match format (Q37, decided 2026-11-26):** **3 periods of 3 minutes.** If it's tied after the third, a **penalty shootout** decides it (§2.6).
  - Note: that's ~9 min of play (~11–12 with faceoffs and breaks), longer than CLAUDE.md's original 3–4 min target. The user chose it.
  - Period and break lengths are Config knobs.
- **A match state machine on the server:** `Waiting → Faceoff → Live → Goal → Faceoff → ... → Intermission → Faceoff → ... → (Shootout) → End`.
  - **Waiting:** fewer than one player per team (Q42).
  - **Faceoff:** players placed in faceoff positions, short frozen countdown, puck dropped.
  - **Live:** the period clock runs. It's stopped during goals, faceoff countdowns and intermissions.
  - **Goal:** a short celebration, then a faceoff at center.
  - **Intermission:** after periods 1 and 2, a **~10 s break** with a banner showing the score and period, then a center faceoff. Teams **don't** switch ends.
  - **Shootout:** only if tied after period 3 (§2.6).
  - **End:** final score, then back to Waiting.
- **The state, score and clock live as attributes on a replicated `Match` object,** so every client can show them.
- **Anything the simulation must agree on** (freeze during a faceoff, who is a goalie) goes through attributes it reads deterministically. Stage 1 proves the exact mechanism, measured for corrections like everything before.
- **A plain HUD:** score, clock, "GOAL!" banner, end screen. Styling comes later.

### 2.2 Goal detection (inside the simulation, server decides)
- **A goal is the whole puck past the goal line, between the posts and under the crossbar.** That's the same goal geometry the puck already collides with (`PuckGoal`), so a goal always matches what you see: a puck can't count as a goal unless it's inside the net shape.
- **Detected on the server** in the simulation step; the server alone changes the score.
- Clients just show it. A client may *predict* a goal a few frames early for effects, but the banner and score follow the server.

### 2.3 Faceoffs (Q38)
- **At match start and after every goal: center ice.**
  - Each team's players go to fixed positions (center, two wings) on their own side.
  - Everyone is frozen for a **3 s countdown** (Q38). The goal celebration before it is ~3 s.
  - The puck drops at the center dot.
  - The two centers battle for it with their sticks. That's just our normal stick-puck physics, no special faceoff minigame.
- These are server teleports: one correction each, drawn as a snap (above the smoothing cap), which is right for a reset.

### 2.4 AI goalies (Q39: wider ~1.5× hitbox, own crease movement, "decent but beatable")
- **Every team gets a goalie: a bot skater** built by `SkaterFactory`, run by a new `BotBrain` brain, `"Goalie"`, on the server only. To clients it's just another remote skater, already handled by Phase 4.
- **Positioning:** stays in its crease, on the line between the puck and the middle of its net, and squares up to the puck. When the puck is shot toward the net, it reacts after a short **reaction time** and moves to where the puck will cross the goal line.
- **Saves come from real physics:** its body hitbox and stick block the puck, so rebounds happen naturally.
- **It's beatable on purpose:** reaction time, lateral speed and positioning error are Config knobs ("difficulty").
- **Movement (Q39):** skating physics (turn with A/D, thrust forward) can't shuffle sideways the way a goalie must. Proposed: goalies get their own movement mode in `SkaterSim`. Inside the crease they can slide in any direction at a capped speed and acceleration, still a physics body driven by the simulation (so prediction keeps working).

### 2.5 Checking (Q40)
- **Bodies already collide.** Proposed first version: a **hard hit** (relative speed into another skater above a threshold) makes the hit player **stumble** for a moment (short loss of thrust, wider turns).
- **No knockdowns yet.** Everything happens inside the simulation, so it's predicted like the rest.

### 2.6 Penalty shootout (Q37, decided 2026-11-26)
- **When:** the score is tied after 3 periods.
- **Format:** teams take turns. **3 rounds** (one shot per team per round), then **sudden death**: one shot each per round until one team scores and the other doesn't.
- **Each attempt is one shooter vs the other team's AI goalie.**
  - The puck starts at center ice with the shooter.
  - Everyone else is parked out of play: frozen and moved off the ice surface (exact spot decided in the build).
  - An attempt ends on a **goal**, a **save**, the puck going **wide or behind the net**, or after **8 s**.
  - **No rebound goals:** once the goalie touches the puck, the attempt ends at its next stop or deflection.
- **Shooter order:** each team rotates through its roster. In a 1v1 the same player shoots every time.
- **The shootout winner gets the win.** The final score shows it as e.g. "3–2 (SO)".
- **Needs AI goalies, so it's built after them** (stage 3).

## 3. Stages

1. **Teams, match flow (periods, intermissions), goals, faceoffs, HUD,** without goalies. Testable with you plus bots.
2. **AI goalies:** movement mode and brain, measured save rates against scripted shots.
3. **Penalty shootout.**
4. **Checking:** stumble on hard hits.
5. **First 3v3 test:** you plus testers (bots fill nothing on the field; field AI isn't planned). Smaller matches (1v1, 2v2) run with the same rules.

## 4. Acceptance checks

**Stage 1**
1. **Goals:** scripted shots
   - 20 that fully cross the line between the posts **count**;
   - 20 that hit a post, the crossbar or the outside of the net, or stop on the line, **don't**.
   Each goal counts once and for the right team.
2. **Flow:** a full match runs by itself: Waiting → Faceoff → Live → Goal → Faceoff → Intermission → … → End over 3 periods. Clock correct (±0.1 s) and stopped outside Live, score correct, back to Waiting after the end. Shortened periods are fine for the test.
3. **Faceoffs:** players and puck reset to the right spots. Frozen players can't move or swing until the drop; then play resumes with 0 corrections of your own skater beyond the teleport.
4. **Server authority:** a client changing its local copy of the score, clock or state changes nothing on the server.

**Stage 2**
5. **Positioning:** the goalie stays in its crease and tracks the puck's lateral position (measured error).
6. **Save rate:** against 50 scripted shots from the slot at 3 difficulty settings: save rates reported, e.g. aiming for ~60–75% from medium range on "normal". Corners and rebounds beat it.
7. **Prediction:** the goalie corrects only when its brain changes its plan (like any remote player), with no extra corrections.

**Stage 3**
8. **Shootout:** a tied match goes to the shootout. Turns alternate correctly. It ends after 3 rounds when decided, otherwise in sudden death. Attempts end on goal, save, wide shot or 8 s, and a rebound after a goalie touch doesn't count. The winner is recorded with "(SO)".

**Stage 4**
9. **Checking:** a hit above the threshold stumbles the target for the set time. Gentle bumps don't. No extra corrections.

## 5. Risks and limitations

- **Goalie AI is the biggest unknown:** too good is frustrating, too weak is pointless. Knobs plus your playtest. It won't make "smart" plays (no poke checks or puck handling) in the first version.
- **Faceoff fairness depends on ping:** your client learns the drop a ping late. A short countdown both players can see helps, and the drop happens on the server at a fixed time.
- **Matches need people:** without field AI, a real 3v3 needs 6 humans. Smaller matches are supported for testing.
- **No lobby or matchmaking yet** (Phase 6): matches run in this place; anyone who joins is put on a team.

## 6. Questions

- **Q37. Match format: ANSWERED 2026-11-26.** 3 periods × 3 min, ~10 s intermissions, no end switch. If tied, a penalty shootout: 1 shooter vs the AI goalie, 3 rounds, then sudden death (§2.6).
- **Q38. Faceoffs: ANSWERED 2026-11-26.** *(2026-12-22: the 3 s countdown was replaced by a puck drop and the center takes it, see LOBBY_PLAN.md §11.)* Center ice at every period start and after every goal. **3 s frozen countdown**, ~3 s goal celebration. The centers battle with normal stick physics.
- **Q39. Goalies: ANSWERED 2026-11-26.** **Wider hitbox (~1.5×, a Config knob)**; their own crease movement (slide in any direction, capped); difficulty starts at **"decent but beatable"** (~60–75% saves from the slot at medium range).
- **Q40. Checking: ANSWERED 2026-11-26.** Stumble on hard hits, no knockdowns (stage 4).
- **Q41. Team look: ANSWERED 2026-11-26.** Home blue, Away red on bodies only. Sticks keep each player's skin.
- **Q42. Starting a match: ANSWERED 2026-11-26.** Auto start once each team has ≥1 player (max 3 per team), plus a Studio-only key that starts a match against a bot opponent.

## 7. Stage 1 results (built and measured 2026-11-26)

**Built** (Studio and /scripts identical):
- `ServerScriptService.MatchServer` (new):
  - teams (smaller team first, body color);
  - the state machine (Waiting → Faceoff → Live → Goal / Intermission → End → Waiting);
  - the clock on server time;
  - faceoffs;
  - calls a match off when a team empties.
  - State lives on `ReplicatedStorage.Match` attributes.
- `Simulation` (init):
  - **faceoff freeze inside the simulation.** The puck attribute `FaceoffFrames` counts down on every machine. While it's above 0, skaters can't skate or turn, sticks still move, the puck is held above the dot and there's no stick contact.
  - **`Practice`:** the R puck key works only outside a match.
  - **`SetServerStepHook`** for the goal check.
- `PuckGoal.goalAt`: the whole puck past the line, between the posts, under the bar, and under the net's back slope.
- `SkaterFactory.place`: the teleport, shared with `TestReset`.
- `Config.Match`: every time and spot.
- `StarterPlayerScripts.MatchHud` (new): scoreboard, clock, your team, banners.
- `DevTestHarness`: `TestMatchConfig`, and **F4** adds or removes a standing bot opponent. `DebugOverlay` has the F4 key and help text.

**One deviation from §4 check 3, flagged for the playtest:** during the countdown, players can still move their **stick** (only skating is frozen). That lets centers set up for the drop. The puck can't be touched until it drops, so moving the stick gives no edge.

**Results** (network simulator at 55/55 ms ±10, 0.5% loss):
1. **Goals: pass.**
   - 20 of 20 goals counted once, for the right team, in both nets: ground shots across the mouth, lifted, angled, resting just past the line, bar-and-in.
   - 22 of 22 non-goals didn't count: posts, square bar hits, off the top of the bar onto the net, wide, the back of the net, dropped on the net top, stopped on the line (0.2 and 0.3 past it).
2. **Flow: pass.**
   - With 6 s periods: live time 6.000 / 6.016 / 6.016 s.
   - The clock stopped through the goal celebration and faceoff, the score was right (Home 1–0), then End → Waiting → the next match started by itself.
   - Removing a team's only skater called the match off.
3. **Faceoffs: pass.**
   - Skaters were placed on their spots facing each other, with W held for the whole 3 s: still at x = −5.00 on server and client.
   - The client predicted the drop at the same step and skated off at once.
   - Corrections: one burst at the faceoff teleport (puck and sticks), plus the bot's own input changes. 0 for your skater from your input.
4. **Server authority: pass.**
   - A client setting the score, the state or the puck's `FaceoffFrames`/`Practice` changed nothing on the server.
   - The puck values were rolled back on the client, and its state text was overwritten at the next change.

**Known limits:**
- A client that edits its own score only fools its own HUD until the next real change.
- More than 6 players join the smaller team anyway: no matchmaking yet (Phase 6).
- With you and the F4 bot alone, matches restart back to back.

**Playtest (2026-11-26):** the user played it ("feels good"). The stick moving during the countdown stays.

## 8. Requested after the stage 1 playtest (not planned yet)

The user asked for these on 2026-11-26. Each needs its own written plan before any code.
- **Goal replay** after every goal: replay the last few seconds of the play before the faceoff.
- **Scoreboard with scorers and assists:** who scored each goal, and who assisted on it.
- **Skater look** (later): bodies, gear, team colors. It ties in with the Phase 7 cosmetics.
- **AI goalie look** (later): a real goalie model and pads, after the goalies play well (stage 2).

## 9. Plan: scorers, assists and the scoreboard (stage 1b, proposed 2026-11-26)

**What it does.** Every goal gets a scorer and up to two assists. The goal banner names them. Holding **Tab** shows a scoreboard with each skater's goals (G), assists (A) and points (P) this match. Only skaters earn credit. Goalies are AI bots, so their touches are ignored (the user's call, 2026-11-26).

**How it works.**
1. **Touches come from the simulation.**
   - `StickPuckContact.step` already knows when a blade touched the puck. It will also return which skater's stick it was: each stick piece gets an `owner` field.
   - `Simulation` passes that skater to the server step hook: `serverStepHook(puck, toucher)`.
   - This only reads state. The puck's physics don't change, so it can't cause mispredictions.
2. **The server keeps a touch list.**
   - The list holds the skaters who touched the puck since the last faceoff, in order. A carry touches the puck on every step, so a skater is added only when they differ from the previous one.
   - The list clears at every faceoff.
   - Puck hits off a skater's body (the hitbox) don't count; only stick touches do.
3. **Crediting a goal.** The attacking team is the team that scored.
   - **Scorer:** the last attacking skater on the list.
   - **Assists:** the attacking skaters just before the scorer on the list, up to two, each different from the scorer. The run back from the scorer stops at the first touch by a defender (Q43).
   - **Own goal:** a defender put the puck in their own net. The scorer is the last attacking skater who touched it, if any (Q44). If nobody on the attacking team touched it, the goal shows as an own goal with no scorer.
4. **Where the numbers live.**
   - Folder `ReplicatedStorage.Match.Stats` holds one entry per skater, keyed by player UserId or bot name. Each entry has attributes `Name`, `Team`, `Goals` and `Assists`.
   - The last goal's names go on `Match` attributes: `LastScorer`, `LastAssist1`, `LastAssist2`.
   - All of this is written only by the server and clears when a new match starts.
5. **HUD (`MatchHud`).**
   - The goal banner shows "GOAL: Name" with the assists underneath.
   - Holding Tab shows a two-column board, Home and Away, sorted by points.
   - During a match, Roblox's own Tab player list is turned off. It comes back in Waiting.

**Why this way.** The server already decides goals inside its simulation step, so the touch that came just before the goal comes from the same step. Nothing new has to be sent between machines.

**Limits.**
- A defender's accidental stick tip breaks the assist chain. We can add a minimum touch time later if this feels unfair.
- If a skater leaves mid-match, their row stays on the board, greyed out, until the match ends.

**Checks**, with scripted bots (the harness gets a "same team" option for its spawned bots):
1. A solo goal: scorer credited, no assists.
2. A goal after two passes: the last passer gets assist 1 and the first passer gets assist 2.
3. A defender touching the puck between the pass and the shot: no assists.
4. An own goal off a defender: the last attacking toucher scores; with no attacking touch, it shows as an own goal.
5. A long carry ending in a goal: one scorer and no duplicate entries.
6. A new match clears the stats; a client writing to `Stats` changes nothing on the server.

**Questions:**
- **Q43:** Should *any* defender stick touch break the assist chain? Recommended: yes, for now.
- **Q44:** On an own goal, should the last attacking skater who touched the puck get the goal? Recommended: yes, like real hockey.
- **Q45:** Should Tab replace Roblox's player list during a match? Recommended: yes.
- **Q46 (goal line look):** the goal check needs the whole puck past the posts' back edge. The painted red line is wider than the posts, so for a few hundredths of a stud a puck that counts can still be touching the paint. Recommended: paint the line 0.2 wide to match the posts. That's a look-only change; the goal rule doesn't change.

**Answers (2026-11-26):** Q43 yes. Q44 yes: a defender's later touch never takes the goal away from the last attacking skater; it only ends the assist search before them. Q45 yes; the user asked what opens the board on gamepad and mobile (answer below). Q46 yes, centered on the posts.

## 10. Stage 1b results (built and measured 2026-11-26)

**Built** (Studio and /scripts identical):
- `StickPuckContact.step` returns the piece that last pushed on the puck. It ignores grazes where the puck was already moving away. The physics are unchanged.
- `Simulation` keeps a map from piece to skater and calls `serverStepHook(puck, toucher)`.
- `MatchServer` adds the touch log, scorer and assist crediting, `Match.Stats` rows and the `LastScorer` / `LastAssist1` / `LastAssist2` / `LastOwnGoal` attributes. Skaters with a `Goalie` attribute are skipped, ready for stage 2.
- `MatchHud` changes:
  - The goal banner shows "HOME: name" with "Assist: a, b" under it.
  - The stats board is held open with **Tab** on keyboard or **View/Back (ButtonSelect)** on gamepad. On touch screens a **Stats** button beside the score toggles it.
  - While the board is open, the center banners hide.
  - Roblox's player list is off during a match and back while waiting.
  - The HUD draws above the dev debug text.
- `DevTestHarness`: `TestSpawnBot` takes an optional team.
- `RinkBuilder` and the place: goal lines are 0.2 wide (`2 × BarRadius`) and centered on the posts (x = ±77). **This change is in the place file; save the place.**

**Results.** The setup: three Home bots and one Away bot. Faceoff spots were moved out of reach of the dot so no stick touched the drop. The puck was slid into each bot's stick in turn (each touch measured on the puck's velocity), then shot into a net. The shot was placed by script, not taken with a stick.

| Case | Expected | Result |
|---|---|---|
| No touches, into Away's net | own goal, no scorer | pass |
| TA1 | TA1, no assists | pass |
| TA3 → TA2 → TA1 | TA1, assists TA2 then TA3 | pass |
| TA2 → TD1 → TA1 | TA1, no assists | pass |
| TA2 → TA1 → TD1, into TD1's own net | TA1, assist TA2 (Q44) | pass |
| TD1 only, into own net | own goal, no scorer | pass |
| TA1 → TA2 → TA1 → TA1 | TA1, assist TA2 only | pass |
| TA2 → TD1, into the West net | Away goal, TD1, no assists | pass |

- **HUD:** the banner read "HOME: TA1 / Assist: TA2". The board listed both teams sorted by points, with your row highlighted. Releasing Tab closed it. The player list was off during the match.
- **Server authority:** a client changing its own `Goals`, `LastScorer`, or adding a fake row changed nothing on the server.
- **Leaving and resetting:** a bot removed mid-match stayed on the board marked "(left)". A new match reset every row to 0, and the bot that had left was no longer listed.

**Not tested:**
- Gamepad View/Back and the touch button. MCP can't send gamepad or touch input. Roblox can also use View/Back for UI navigation, so check it when we evaluate controllers (Phase 8).
- A goal scored with a real stick shot. The touch-then-goal path is the same.
- The final layout fix (DisplayOrder, banners hidden under the board), which was made after the screenshot.

**Playtest (2026-11-26):** the user played stage 1b ("feels good"). Committed 6914c38.

## 11. Stage 2 build plan: AI goalies (proposed 2026-11-26)

This adds the build details to §2.4. Three findings from the code change parts of it:

1. **Pucks on the ice pass under every skater.** The hitbox starts 0.3 above the ice (Q36). A goalie built the same way would let every low shot through. **A goalie's hitbox must reach the ice.**
2. **A server-only brain causes constant corrections.**
   - §2.4 runs the goalie brain on the server and sends its inputs out like a remote player's.
   - Phase 4 measured one correction on every client for each input change of a remote skater.
   - A goalie tracking the puck changes its input nearly every frame, so it would correct almost every frame.
3. **The crease isn't defined yet**, and the rink has no crease marking.

### 11.1 Proposal

**A goalie that every machine simulates (Q47).**
- The goalie's "brain" becomes part of the shared simulation (`Simulation/GoalieSim`). It runs on the server *and* on every client, from the same inputs:
  - the simulated puck;
  - the goalie's own state;
  - Config.
- So a client predicts the goalie exactly, the way it predicts the puck. The goalie only corrects when the puck itself was mispredicted, for example another player's shot that arrives a ping late, and then together with the puck.
- No goalie inputs are sent at all. Its state (reaction timer, shot target) lives in attributes on its Root, which the simulation already predicts and rolls back.
- No randomness, so every machine computes the same thing (Q51). Difficulty comes from reaction time, speed, acceleration and how far out it plays.

**Body (Q48).**
- The goalie is built by `SkaterFactory` like everyone else, with these differences:
  - Its **hitbox is 1.5× wide (3.3) and reaches the ice** (no clearance), because the pads cover the ice.
  - The **Root**, which bumps skaters, keeps the normal size.
  - The body is a darker shade of the team color. The real goalie look comes later.
- It holds a normal stick, **blade flat on the ice in front of its middle** (a fixed aim; no poke checks in v1).
- Its stick touches already earn no credit (stage 1b).

**Movement: a goalie mode in the simulation.**
- Instead of skating (`SkaterSim`), it slides in any direction toward a target point, up to `MaxSpeed` and `Accel` (Config knobs).
- It always turns to face the puck.
- The target point is kept inside the crease.

**Positioning, every step:**
- **Angle play:** stand on the line from the puck to the center of the goal line. Come out further (up to `MaxDepth`) when the puck is far away and play deeper when it's close.
- **Puck behind the goal line:** hug the post on the puck's side.
- **Shot reaction:**
  - A shot is a puck moving toward the mouth faster than `ShotSpeed`, on a path that crosses the goal line within the posts plus a margin.
  - Once one is seen, after `ReactionTime` the goalie heads for the point where that path crosses its own depth line.
  - With capped speed, a quick shot to the far side beats it, a shot it's already square to doesn't, and rebounds come from the real hitbox and stick physics.
  - The shot plan ends when the puck stops heading at the net.

**Difficulty presets:** `Config.Goalie.Difficulty` = "Easy" / "Normal" / "Hard", each a set of `ReactionTime`, `MaxSpeed`, `Accel` and `MaxDepth`. Q39's target is "Normal", saving ~60–75% from the slot at medium range.

**Crease (Q49).**
- A half circle of **radius 6** in front of each goal. Our 6-wide goal matches a real 6 ft goal, so this matches a real crease.
- `RinkBuilder` paints it light blue, look only.
- The goalie plays from 0.5 up to `MaxDepth` (Normal: 3) out from the goal line.

**When goalies exist (Q50).**
- `MatchServer` builds one goalie per team at match start (`Goalie_Home`, `Goalie_Away`). It places them in their crease at every faceoff and removes them back in Waiting.
- They don't count toward team size or toward starting a match.
- In Waiting (practice) there are none. The F4 bot already starts a match with goalies.

**No covering the puck in v1 (Q52).**
- A puck stopped at the goalie stays loose, and anyone can poke at it.
- Freezing it would need a whistle and faceoff dots in the zones, which we don't have.

### 11.2 Checks

These replace §4 checks 5–7.
5. **Positioning:**
   - With the puck moved around the zone (slot, wings, behind the net), the goalie stays in its crease.
   - Its lateral error from the puck-to-net line is measured once it settles.
   - It hugs the near post when the puck is behind the line.
6. **Save rate:**
   - 50 scripted shots per difficulty, from the slot at ~15–25 studs, aimed across the whole mouth (a fixed spread, the same set for each difficulty).
   - Reported per difficulty and per target zone.
   - "Normal" is tuned to ~60–75%.
7. **Prediction:**
   - Your own shots on the goalie: 0 goalie corrections.
   - A bot's shot: goalie corrections only together with puck corrections.
   - Measured with the network simulator on.

### 11.3 Questions

- **Q47:** Should the goalie be simulated on every machine, instead of a server-only brain? Recommended: yes (no constant corrections).
- **Q48:** Should the goalie's hitbox reach the ice, 1.5× wide, holding a normal stick flat in front? Recommended: yes.
- **Q49:** A crease half circle of radius 6, painted, with the goalie playing up to 3 studs out on Normal? Recommended: yes.
- **Q50:** Goalies only during matches, not in practice? Recommended: yes for now; the Phase 6 practice rink can add one.
- **Q51:** No randomness in v1, so difficulty comes from reaction, speed and depth only? Recommended: yes.
- **Q52:** No covering or freezing the puck in v1? Recommended: yes.

**Answers (2026-11-26):** all six approved, with these notes:
- Q47: reaction time counted in sim ticks, and all goalie state in the rollback snapshot. Mobile was out of scope: keyboard and mouse only.
- Q48: skaters must not be able to push the goalie.
- Q50: keep practice goalies easy to switch on.
- Q52: a puck sitting in a crease for a few seconds goes back to a center faceoff.
- Testing: add a check that the goalie's state matches on server and client.

## 12. Stage 2 results so far (built and measured 2026-11-26, UNCOMMITTED)

**Built** (Studio and /scripts identical):
- `Simulation/GoalieSim` (new), with state in Root attributes `Heading`, `ShotTicks` and `ShotCross`.
  - Angle play, post hug, shot detection and the reaction counted in ticks.
  - **While the reaction runs, it holds still.** Without this, angle play kept following the sliding puck with no delay. Found in testing.
  - Then it moves to block, sliding with capped speed and acceleration, and faces the puck (±60°).
- `Simulation` steps goalies with `GoalieSim` and a fixed stick input (aim 0.2, 0), on every machine.
- `SkaterFactory.build(name, cf, goalie)`: a hitbox 1.5× wide that reaches 0.1 below the ice, and body density 100.
- `MatchServer`:
  - builds `Goalie_Home` and `Goalie_Away` at match start, right at their crease spot. Building elsewhere and moving the model before parenting left the welded hitbox 75 studs away; found and fixed.
  - places them at every faceoff and removes them in Waiting;
  - uses `Config.Goalie.InPractice` for practice goalies;
  - keeps goalies out of team counts and stats, with a darker body color;
  - runs the crease stall faceoff.
- `Config.Goalie` holds every knob and the Easy / Normal / Hard presets.
- `RinkBuilder.buildCreases`: light blue half circles of radius 6, already painted in the place. **Save the place.**
- `DevTestHarness.TestConfig`.

**Measured** (network simulator 55/55 ms ±10, 0.5% loss):
- **Check 5, positioning: pass.**
  - Slot and point: on the puck-to-net line within 0.000–0.19.
  - Depth 2.1 at 17 studs, 3.0 from the point, 1.5 up close.
  - Behind the net and on the goal line extended: hugs the near post.
  - Sharp wing angles: stops at the post limit (1.2 off the line, by design).
  - Always inside the crease.
- **Check 7 / the user's state check: pass.**
  - 50 server-placed shots, about 100 puck teleports.
  - On the client, all 66 goalie corrections came in the same correction event as a puck correction. 0 goalie-only corrections.
  - Measured before the hold fix, which is deterministic too. Re-measure after tuning.
- **Q48, no pushing: pass.** A skater rammed the goalie at 23.6 studs/s; the goalie moved 0.00.
- **Q52, crease stall: pass.** A puck left in the crease went back to a center faceoff after 3.02 s, with the clock stopped.
- **Check 6, save rate: the target is not reachable with the current design.**
  - The setup: 50 ground shots at 45 studs/s, from 15–25 studs at ±35°, aimed evenly across the mouth. The goalie was set: the puck rested 0.8 s before each shot.
  - (An early batch of runs was invalid: `execute_luau` has its own Config copy, so its presets never reached the game. These numbers use `TestConfig`.)

| Body | Movement | Saves |
|---|---|---|
| 1.5× | never reacts | 92% |
| 1.5× | Normal (10 ticks, 14, 70) | ~98–100% |
| 1.0× | never reacts | 84% |
| 1.0× | Normal | 98% |
| 1.0× | 14 ticks, 10, 40 | 96% |
| 1.2× | 14 ticks, 10, 40 | 100% |
| 1.5×, corner shots only (2.0–2.7 from the middle) | Normal / 14 ticks, 10, 40 | 97% / 97% |

  - Sanity check: with no goalie, 12/12 of the same shots scored.
  - **Why:** a goalie squared up to a resting puck blocks most of the mouth even standing still. Its full-height box also covers the top corners. Reaction and speed only push saves higher.

**Open: Q53 (how the goalie becomes beatable).** Options:
- **A. Shape (recommended).** Pads 1.5× wide from the ice up to ~1.5 studs; above that, the body is 1.0× wide (2.2). Low shots are mostly saved, and **lifted shots to the upper corners** score. That rewards the lift skill (blade tilt) the way real hockey rewards going top shelf.
- **B. Imperfect tracking (recommended with A).** Angle play follows a moving puck at a capped `TrackSpeed` below `MaxSpeed`. Quick lateral passes and a moving shooter catch it out of position; a set shot from a still puck mostly doesn't.
- **C. Narrower overall.** Measured: alone it barely helps (96–98%).
- **D. Keep it strong against set shots** (close to real high-danger save rates of ~85%) and rely on passes and rebounds. Tune by playtest.
- **New check 6 for A+B:** a shot mix of low corners, lifted corners and shots right after a lateral puck move. Normal at ~60–75% across the mix.

## 13. Q53 answered and built: goalie shape + tracking (2026-11-26, playtested 2026-11-28)

**Answer:** a mix of A and B. Low shots must still be able to score, through the five-hole and into the corners.

**Built** (Studio and /scripts identical):
- **Shape (A).** The goalie's puck collider has three welded parts (`SkaterFactory`):
  - `PadLeft` and `PadRight`, from 0.05 under the ice up to `PadHeight` 1.5, spanning `PadSpanScale` 1.3 skater widths. Between them is a five-hole of `FiveHoleWidth` 0.6; the puck is 0.5.
  - `Hitbox`, the body: from `FiveHoleHeight` 0.9 up, `BodyWidthScale` 1.0 wide, so the top corners are open.
- **Tracking (B).** Each preset has a `TrackSpeed`, the speed cap while following the puck. Stopping for a shot and blocking it use `MaxSpeed`.
- **Blocking:** a low shot (under 0.9 where it crosses the goalie) is taken on the nearer pad, and a higher one on the body. Closing the five-hole takes a slide too. Before this the goalie centered itself on every shot, so the body or the stick blocked everything.
- **The goalie's stick moved to aim (0.45, 0):** blade low in front of the right pad. At 0.2 it sat across the five-hole.

**Final presets:**

| Preset | ReactionTicks | MaxSpeed | Accel | MaxDepth | TrackSpeed |
|---|---|---|---|---|---|
| Easy | 16 | 7 | 28 | 2.5 | 2.5 |
| Normal | 13 | 8 | 35 | 3 | 3 |
| Hard | 10 | 10 | 50 | 3.2 | 4 |

**Check 6, the new shot mix.**
- The mix: 60 shots at 45 studs/s, sides alternating within each shot type:
  - 20 low corners, aimed 2.0–2.7 from the middle;
  - 10 five-hole;
  - 15 lifted corners, 2.0–3.5 high;
  - 15 pass-then-shoot from 8–13 studs: a sideways pass at 25 for 0.3 s, then a low shot toward the side it's moving to.
- Saves, with **stick side** = the goalie's right:

| | Total | Low corners | Five-hole | Lifted | Pass-then-shoot |
|---|---|---|---|---|---|
| Easy | **63%** | 19/20 | 4/10 | 8/15 | 7/15 |
| Normal | **75%** | 20/20 | 7/10 | 11/15 | 7/15 |
| Hard | **85%** | 20/20 | 8/10 | 13/15 | 10/15 |

- **Hard low corners at 60 studs/s vs Normal:** 12/20 saved, so 8 went in. Low corners are beatable with a hard shot; at 45 the goalie gets a pad there in time.
- Stick side low is strong: the blade sits 2.3 out in front of the right pad and knocks those shots wide. Almost every pass-then-shoot to the stick side is saved, and almost every one to the glove side scores.
- Test lessons:
  - An early mix always sent low and pass shots to the stick side, which inflated saves.
  - Pad resizes for the test need the weld turned off; a welded part keeps its old offset.

**Prediction / the user's state check**, network simulator on (55/55 ms ±10, 0.5% loss), final Config:
- **Your own skater pushing the puck at the goalie (client input, a 17.8 studs/s shot, saved): 0 goalie corrections, 0 puck corrections.**
- 24 server-placed shots: 25 goalie corrections.
  - 23 came in the same event as a puck correction.
  - 1 at goalie spawn.
  - 1 was rotation only, 0.37 s after a server puck teleport. That's a knock-on of the test's teleports.

**Playtest (2026-11-28):** "goalies feel pretty good, challenging enough." Scoring is easier from close in than from distance; the user may tweak that later. Movement is "really natural." Stage 2 accepted.
- Added for the playtest: the **G** key (DebugOverlay, client only) shows the goalie's pads (orange) and body (cyan) colliders.
- The crease markings live in the place file, so the place must be saved.

## 14. Plan: goal replay (proposed 2026-11-28)

The user asked for this after the stage 1 playtest (§8). Agreed order: goalies, then the replay, then the shootout (stage 3), then checking (stage 4).

**What it does:** after every goal, each player watches the last few seconds before the goal from a TV-style camera, then the next faceoff starts as now.

### 14.1 How it works

**Each client records its own screen (new client script `ReplayController`).**
- Every frame, after all the look scripts have drawn (`RenderPriority.Last + 1`), it stores the pose of what this screen shows:
  - each skater body (`Root`), goalies included;
  - each stick look (its pieces, plus the shaft's length, which changes every frame);
  - the puck look.
- It keeps the last `Config.Replay.BufferSeconds` (6 s) in a ring buffer. With 8 skaters that's roughly 30,000 poses, a few MB at most.
- **Why the client and not the server:**
  - Nothing new crosses the network. A server recording would mean sending ~6 s × 60 frames of every part to every client at each goal.
  - Each player sees the play the way it looked on their screen, smoothing included. A server recording would show the server's view, which lags each client's.

**The server only adds time for it.**
- New match state `Replay` between `Goal` and the faceoff: `Goal` (live view + banner, `Config.Match.GoalCelebration`) → `Replay` (`Config.Replay.Length`) → `Faceoff`.
- The clock is already stopped during `Goal`, so the replay costs no game time.
- No other server changes. Scores, credit and goal detection are untouched.

**Playback (client only).**
- When the client sees `State = "Goal"`, it keeps recording `Config.Replay.AfterGoal` (0.75 s) so the puck is seen hitting the net, then freezes the buffer.
- When `State = "Replay"`: it builds look-only copies of the bodies, sticks and puck in a client-only folder, and hides the real ones on this screen (`LocalTransparencyModifier`). Your own body is shown in the replay; in first person it is hidden.
- A replay camera bound just after `BreakawayCamera` takes over the camera only while the replay runs.
- The real simulation keeps running underneath, untouched. Moving during the replay does nothing that matters, because the faceoff puts everyone on their spots.
- When `Replay` ends (or the state changes for any reason), the copies are removed, the real looks come back, and the first-person camera resumes.
- HUD: a "REPLAY" tag, with the scorer and assists on screen.

**Downtime per goal:** today 3 s, then the 3 s faceoff countdown. With a 2 s celebration and a ~6 s replay it becomes ~8 s, then the countdown.

### 14.2 Limitations

- **The camera leaves first person.** CLAUDE.md says gameplay is strictly first person. The replay is a non-playable cutscene between plays, so I read it as allowed, but this is the user's call (Q54).
- **Each player's replay is slightly different,** because each is what that screen drew. Other skaters differ by ~0.1 studs between screens (Phase 4 numbers). Not visible in a cutscene.
- **A player who joined less than 6 s before the goal** gets a shorter replay.
- **Shootout goals get no replay** in this stage, unless the user wants them (stage 3 decides).

### 14.3 Checks

1. **Recording cost:** under 0.3 ms per frame on the client, and the buffer stays the same size over a whole match.
2. **The goal is in the replay:** in 10 test goals (wrist shots, lifted shots, a rebound, an own goal), the replayed puck crosses the goal line inside the replay.
3. **No effect on play:** 0 corrections caused by the replay; afterwards every real look is visible again and the camera is back in first person, on the scorer's screen and on another player's.
4. **Timing at 55 ms lag:** the replay starts and ends inside the `Replay` state on every client, and the faceoff countdown starts after it.

### 14.4 Stages

One stage: `ReplayController` (new), `Config.Replay` (new), the `Replay` state in `MatchServer`, and the "REPLAY" tag in `MatchHud`.

### 14.5 Questions

- **Q54, camera:** A) TV camera high along the side boards, following the puck (recommended); B) behind the net, looking out; C) chase camera behind the scorer; D) TV camera, then the last second again from behind the net.
- **Q55, length and speed:** A) the last 5 s, with the final second at half speed (recommended); B) 5 s, all at full speed; C) 3 s at full speed.
- **Q56, skipping:** A) no skip in the first version (recommended: same timing for everyone); B) any player can skip their own and look at the live rink; C) skip when everyone presses the skip key.
- **Q57, celebration before the replay:** A) shorten it from 3 s to 2 s (recommended); B) keep 3 s; C) none, the replay starts right away.

**Answered 2026-11-28:** Q54 A (TV camera along the side boards, following the puck; the user accepts leaving first person for the replay). Q55 A (last 5 s, final second at half speed). Q56 A (no skip). Q57 B (keep the 3 s celebration, so ~9 s per goal before the countdown).

**Changed 2026-12-22 (user):** the TV camera is replaced by a puck camera, see §26.
**Changed 2026-12-24 (user):** the replay is 9 s, with 3 s after the goal for the goal effect (COSMETICS_PLAN.md §8).

## 15. Goal replay results (built and measured 2026-11-28, playtested the same day)

**Built** (Studio and /scripts identical):
- `StarterPlayerScripts.ReplayController` (new, client only): records, prepares the clip, plays it back, TV camera.
- `Config.Replay` (new): lengths, slow-motion, camera placement and zoom. `Duration` (7.5 s) is computed from them.
- `MatchServer`: new state `Replay` after `Goal` (3 s), then the faceoff.
- `MatchHud`: during the replay the center stays clear; a "REPLAY  HOME GOAL: name" tag (plus assists) sits at the bottom.

**Checks** (network simulator on: 55/55 ms, ±10 jitter, 0.5% loss; Studio unfocused, so ~15 fps):

| Check | Result |
|---|---|
| 1. Recording cost | 0.010 ms/frame with 4 skaters (37 parts); ~0.02 ms estimated for 8. The buffer is cleared after every replay and between plays. **Pass** |
| 2. The goal is in the replay | The replayed puck enters the net 6.0 s in (4 s full speed + 1 s at half speed), in each of 4 test goals. It stayed near the screen center in all 113 frames of the measured replay (never off screen). **Pass** (all test goals were server-placed shots, not stick shots) |
| 3. No effect on play | No console errors. Afterwards: the replay copies removed, real looks visible again, your own body still hidden in first person, FOV back to 95, own skater still Predicted. The replay writes nothing to the simulation by design. **Pass** (corrections not counted separately) |
| 4. Timing under lag | Server: Goal 3.0 s → Replay 7.5 s → Faceoff. Client: replay on screen 7.4 s, inside the Replay state. **Pass** |

**Notes for the playtest:**
- **Zoom:** `FrameWidth` 55 studs gives a vertical FOV of ~24–29°. The whole play fits, but the puck is small on screen. A smaller `FrameWidth` zooms in.
- The camera stops sliding 24 studs short of each end board, so it looks into the corner at goals instead of standing beside the net.
- In the screenshot test the first ~3 s showed the puck still at center ice, because the test teleported the puck. In real play the clip is continuous.
- Downtime per goal is now 3 s celebration + 7.5 s replay + 3 s countdown.

**Playtest (2026-11-28):** "really great job, love the camera angle/follow and slomo is perfect!" Accepted as built. The user noted the camera may need adjusting for other rink maps. The camera is placed from `Config.Rink`, so a rink of another size moves it automatically. Only scenery near the -Z glass, closer than `CameraBack` (14 studs), could block it.

## 16. Stage 3 build plan: penalty shootout (proposed 2026-11-28)

The rules were decided in §2.6 (Q37): a tie after 3 periods goes to a shootout, 3 rounds then sudden death, one shooter against the other team's AI goalie, 8 s per attempt, no rebound goals. This section is how to build it.

### 16.1 Flow (server, `MatchServer`)

New match state `Shootout`, entered from `endPeriod` when period 3 ends tied. Each attempt runs through three phases, published as attributes on `Match`:
1. **Setup, 2 s.** The shooter is placed 3 studs behind the center dot, facing the net they shoot at (Home shoots at the east net, Away at the west, as in regulation). The puck is held on the dot with the existing countdown (`FaceoffFrames`), so it drops at the same simulation step on every machine. HUD: "Shootout: round 2 · HOME · BaconKing2272", then the countdown.
2. **Attempt, up to 8 s.** It ends on:
   - **Goal:** the existing goal check.
   - **Save:** the goalie touched the puck (rule in Q59).
   - **Miss:** the puck crossed the goal line extended without going in (wide or behind the net).
   - **Time:** 8 s ran out.
3. **Result, 1.5 s.** "GOAL!", "SAVE" or "MISS" on the HUD, and a mark in the shootout tally (● goal, ○ no goal per attempt, per team).

**Turns:** Home, Away, Home, ... Each team rotates through its roster in join order; in a 1v1 the same player shoots every time.

**When it ends:**
- After 3 rounds, or earlier when one team can't catch up (e.g. 2–0 after 2 rounds).
- Otherwise sudden death: full rounds until one team scores and the other doesn't.
- Then `End` with the winner. How the result is counted is Q60.

**If a shooter leaves:** the next player on that team shoots. If a team empties, the match is called off, as now.

### 16.2 Parking everyone else (simulation)

- **New puck attribute `Shooter`** (the shooting skater's model name; empty outside an attempt), next to `FaceoffFrames` and `Practice`. That keeps the rule inside the shared simulation, so every machine applies it on the same step and a client predicts it exactly.
- **While `Shooter` is set, every other skater is frozen:** the same `frozenInput` the faceoff uses, so they can't skate.
- **Their sticks are left out of puck contact:** a parked stick can't touch the puck even if the puck reaches them.
- **Where they're parked:** in a row along the +Z side boards around center ice. That's the side opposite the TV camera, so it doesn't block the view. They stand on the ice, but frozen and out of the play. (§2.6 said "off the ice"; we have no floor outside the boards, and this does the same job with far less building.)
- **The goalie at the other net keeps running** as now. It's harmless.

### 16.3 Goalie touch detection (server)

- **The goalie's stick:** already reported by the simulation, as for credit.
- **The pads and body:** these are Roblox physics collisions, so the server watches for them: the puck's velocity changes sharply in one step (more than ~4 studs/s) while it is within the goalie's reach.
- Only the server needs this, because it decides the result. Clients just show it.

### 16.4 What players see

- **The shooter:** normal first-person play.
- **Everyone else:** see Q58.
- **HUD:** the tally (one row per team, ● / ○ per attempt), the round, the shooter's name, the attempt timer and the result.

### 16.5 Checks (check 8, made concrete)

1. **Flow:** a tied match goes to the shootout, turns alternate Home/Away, and rosters rotate (tested with 2 per team using bots).
2. **Ending:** 3-round finishes (3–1, 2–0 after 2 rounds) and sudden death (1–1 after 3 rounds, then one scores and the other misses) produce the right winner.
3. **Attempt endings:** a scripted goal, save (pad, body, stick), miss (wide, behind the net) and timeout each end the attempt correctly. A rebound shot after a save doesn't count.
4. **Parking:** parked skaters can't move or touch the puck. Parking costs no extra corrections beyond the one placement teleport (network simulator on).
5. **The winner is recorded,** and the end screen shows the result with "(SO)".

### 16.6 Questions

- **Q58, what non-shooters see during an attempt:** A) the TV camera from the replay, following the live puck (recommended: everyone sees the attempt well); B) their own first-person view from the bench row.
- **Q59, goalie touches:** A) once the goalie touches the puck the shooter can't play it again; the attempt ends when it stops, hits the boards or 1.5 s pass, and it only counts if that same deflection goes in (recommended, like real shootouts); B) any goalie touch ends the attempt at once as a save.
- **Q60, how the shootout counts:** A) NHL-style: the winning team gets one goal added to the final score ("3–2 (SO)"), and shootout goals don't count in player stats (recommended); B) final score stays tied, shown as "2–2, HOME wins (SO)"; shootout goals don't count in player stats.
- **Q61, replays during the shootout:** A) only the winning goal gets a replay (recommended); B) no replays; C) every shootout goal.

**Answered 2026-11-28:**
- **Q58:** first person; non-shooters "line up on the ice left and right sides with their team". Built as: each team in a row along its own side boards at center ice (Home along −Z, Away along +Z), facing the ice. The +Z-only row in §16.2 is replaced by this.
- **Q59:** A (no rebounds).
- **Q60:** A (NHL style).
- **Q61:** A (only the winning goal gets a replay).

## 17. Stage 3 results: penalty shootout (built and measured 2026-11-28, playtested the same day)

**Built** (Studio and /scripts identical):
- `ServerScriptService.Shootout` (new module): turn order, win rule, shooter and row spots, attempt endings (goal, save with no rebounds, miss, far net).
- `MatchServer`: a tie after the last period → `Shootout` state (Setup → Attempt → Result per attempt). The winning goal gets the normal Goal → Replay, then End. The final score includes the winner's extra goal (Q60). Mid-shootout joiners go to their team's row.
- `Simulation`: puck attribute `Shooter` parks every other field skater (frozen, stick out of puck contact) on every machine.
- `Config.Shootout` (new): all timings and distances.
- `MatchHud`: tally under the scoreboard (● goal, ○ no goal), "Round N  TEAM: name" plus the attempt timer, countdown, GOAL! / SAVE / MISS / TIME, clock shows "SO", end screen "Final 0 - 1 (SO)".
- `ReplayController`: records during attempts too, and starts fresh at each attempt, so the winning goal's replay shows only that attempt.

**Checks** (1v1 against a bot, network simulator on 55/55 ms ±10, 0.5% loss; periods shortened to one 4 s period to force a 0–0 tie):

| Check | Result |
|---|---|
| Win rule (logic) | 15 cases incl. early finishes (2–0 after 2 rounds, 0–2 with 1 shot left) and sudden death. **Pass** |
| 1. Flow | Shootout started on the 0–0 tie. Turns alternated Home/Away. Rounds 1–4 shown. **Pass** (roster rotation with 2+ per team not run live; the code takes the team's attempt count modulo roster size) |
| 2. Ending | 1–1 after 3 rounds → sudden death → Home save, Away goal → Away wins: Goal (3 s) → Replay (7.5 s) → End "AWAY WINS, Final 0 - 1 (SO)" → Waiting. **Pass** |
| 3. Attempt endings | Scripted: save (shot into the goalie's pads) → SAVE 1.5 s after the shot; wide → MISS (0.6 s); nothing → TIME at 8 s; in → GOAL. **Pass** (rebound-after-save and a stick save not run: they need the shooter's or goalie's real stick) |
| 4. Parking | Your parked skater moved at most 0.005 studs over 130 frames of the bot's attempts. Each skater was in its team's row (0, ±35.5). **Pass** (corrections not counted separately) |
| 5. Result recorded | Winner Away, `ShootoutWin` true, score 0–1, the tally kept on the end screen and cleared at the next match. **Pass** |

No console errors.

**For the playtest:**
- Parked players face straight across the ice, so the attempt happens to their left or right. RMB free-look turns the view.
- Goalie pad/body touches are spotted by the puck's sudden change of path near the goalie. A shot off the post right next to the goalie also counts as a goalie touch (no rebound allowed). The result is the same as in a real shootout.

**Playtest (2026-11-28):** "worked great". The user asked for a little more time per attempt to be more forgiving, so `Config.Shootout.AttemptTime` went from 8 s to 10 s. Everything else is accepted as built.

## 18. Stage 4 build plan: checking (proposed 2026-11-28)

Decided in Q40: a hard hit makes the hit player **stumble** for a moment; no knockdowns. This section is how to build it.

### 18.1 How a hit is detected (inside the shared simulation)

- **Bodies already collide.** Each skater's `Root` box hits the others through Roblox physics, so the bump itself (momentum exchange) exists today. Checking adds the stumble on top.
- **New module `Simulation/Checking`**, run every simulation step before the skaters move, on every machine. A hit is predicted and rolled back like everything else, with no new network messages.
- **Per pair of field skaters** (not goalies, not parked shootout skaters):
  - Treat each body as a circle about its own width across.
  - Compute the **closing speed**: how fast they're moving toward each other along the line between them.
  - A hit happens when they will touch within this step and the closing speed is at least the threshold (Q63).
- **No memory between steps:** right after impact the physics bounce makes the closing speed ~0. A skater who's already stumbling can't be stumbled again until it ends, so one hit counts once. Custom state in Lua tables wouldn't survive a rollback; this way the only state is one root attribute.
- **Who stumbles (Q62):** the hitter is the one moving faster toward the other; the one hit is the other.

### 18.2 The stumble

- **Root attribute `StumbleFrames`,** counted down in `SkaterSim` like `FaceoffFrames`. Its length grows with how hard the hit was: 0.5 s at the threshold, up to 1.2 s at full sprint speed.
- **While stumbling:**
  - thrust drops to ~20%;
  - no sprint and no jump;
  - turning is halved;
  - edge grip is lower, so the hit carries the player sideways (the "wider turns" from §2.5).
  - What happens to the stick is Q64.
- **Feedback** (client look only): a short camera wobble for the stumbling player. Sound comes in Phase 8.
- **All numbers** go in a new `Config.Checking` section.

### 18.3 Limitations

- **Bodies are boxes, so hit angles are approximate.** A glancing brush along the side won't count. A square hit at speed will.
- **Prediction:** a hit on another player's skater is predicted from their last known input. If they turned at the last moment, the stumble can appear and then be corrected away, like any remote-input correction today.
- **No penalties** for hits (no penalties at all in this version, per CLAUDE.md).

### 18.4 Checks

1. **Threshold:** scripted collisions (a bot driven into a standing skater, and head-on) at 8, 12, 15, 20 and 28 studs/s closing speed. Stumbles only at and above the threshold, with the expected length.
2. **Who:** the hitter doesn't stumble on a rear or side hit. Head-on follows Q62.
3. **One hit, one stumble:** pressing against someone after a hit doesn't stumble them again.
4. **Prediction:** with the network simulator on, your own stumble when a bot hits you costs no corrections beyond the usual one per remote input change.
5. **No side effects:** goalies, parked shootout skaters and faceoff freezes aren't affected.

### 18.5 Questions

- **Q62, who stumbles:** A) only the player who was hit (moving less toward the other), but both when two players charge each other head-on (recommended); B) only the player who was hit, always; C) both, always.
- **Q63, how hard a hit must be:** A) closing speed 15 studs/s: a sprint (28) into a standing player, or cruising (23) into someone gliding at 8 (recommended); B) 20: only big hits; C) 10: most bumps count.
- **Q64, the stick during a stumble:** A) still works; the stumble is in the legs only (recommended for a first version); B) goes limp: stick input is ignored, so you'll likely lose the puck; C) like B, plus the puck is knocked loose from the blade.
- **Q65, goalies:** A) can't be checked and don't check anyone; their bodies are already too heavy to push (recommended); B) skaters who run into the goalie stumble themselves.

**Answered 2026-11-28:**
- **Q62:** A (the hit player; both on a head-on).
- **Q63:** A (15 studs/s).
- **Q65:** A (goalies can't be checked).
- **Q64, the user's own answer, which changes Q40:** "should be stunned for a few seconds, ragdolling/rolling on the ice if hit hard, smaller hits should just bump players a little like how it already is, should have a speed threshold for this."

So there's **no stumble tier.** Below 15 studs/s a hit is the plain physics bump of today. At 15 and above, the hit player is **knocked down**.

### 18.6 Revised: the knockdown (replaces §18.2)

- **Root attribute `DownFrames`,** counted down in the simulation. While it's above 0:
  - **The body really falls.** The `Upright` constraint that keeps the box standing is switched off, and the hit adds a push along the hit direction plus a tip-over spin, so Roblox physics tumbles and slides the body across the ice. Other skaters and the puck collide with the body where it actually lies.
  - **No control:** skating, turning, sprint and jump inputs are ignored. Ice drag (`Config.Checking.DownDrag`) slows the slide.
  - **The stick can't touch the puck,** so a hit player loses it.
  - **Getting up:** for the last `GetUpTime` (~0.5 s) `Upright` comes back on and eases the body back to standing, facing the way it ended up. Then control returns.
- **One knockdown at a time:** a player who is down can't be knocked down again until they're up, though they can still be pushed around physically.
- **Until the skater model exists** (the "skater look" request in §8), what falls is the body box. A rig with limbs can later be drawn over it as a ragdoll look.
- **Prediction:** a tumbling body is plain Roblox physics. Server Authority predicts and rolls it back like the puck, but a tumble is harder to predict than skating, so expect some corrections on knocked-down players. I'll measure them.
- **Q66, stun time:** scaled from 1.5 s at the threshold to 3 s for a full-sprint hit, getting up included.
- **Q67, camera while down:** it drops toward the ice with a short shake and a gentle roll, stays readable, and rises back up during the get-up.

## 19. Stage 4 results: checking and knockdowns (built and measured 2026-11-28, playtested the same day)

**Built** (Studio and /scripts identical):
- `Simulation/Checking` (new): hit detection and the knockdown.
- `Simulation` (init): runs the hit check each step before skaters move (not during a faceoff countdown; not for goalies or parked shootout skaters). Knocked-down skaters skip `SkaterSim`, and their sticks are out of puck contact.
- `Config.Checking` (new).
- `SkaterFactory.place` ends any knockdown, so faceoffs and shootout placements stand everyone up.
- `CameraController`: the knockdown camera (Q67).

**A change from §18.6, found in testing:** a physics-only tip-over doesn't work. The skaters' ice is frictionless, so the feet never catch: with the `Upright` constraint off, the box rocked back up (at most ~11° of tilt). Instead, while down, `Upright` stays on and aims the body at lying flat along the hit, then rolls it along the ice. A harder hit means more roll: up to 1 full roll at a full-sprint hit. This is deterministic, so prediction keeps working.

Two more fixes:
- **The landing bounced** the body up ~3 studs. Upward speed while lying is now capped at 2 studs/s.
- **The get-up launched it to ~30 studs:** standing back up at full speed swung the lower half into the ice. The get-up now turns slowly (`GetUpResponsiveness` 10) and raises the body steadily to standing height.

**Checks** (two bots on the same team so no match starts; network simulator on):

| Check | Result |
|---|---|
| 1. Threshold | Rear hits at 12: plain bump, nobody down. At 16 / 20 / 28: the hit player down for 1.58 / 2.07 / 2.98 s (design: 1.5–3 s, scaled). A bot set to exactly 15 slows below it before contact, so it doesn't count. **Pass** |
| 2. Who | The hitter never went down on rear hits; head-on 14+14: both down; head-on 22 vs 6: only the slower one. **Pass** |
| The fall | The body lies flat (up vector ≤ 0.03; −0.35 with the roll on hard hits), slides 11 / 15 / 29 studs for 16 / 20 / 28, and stands back up at its normal height (2.80). The highest point during a knockdown is 3.10, so no launch. **Pass** |
| 3. One hit, one knockdown | `DownFrames` only starts when not already down. Repeated runs were clean. **Pass** (pressing into a downed player not scripted separately) |
| 4. Prediction (you hit by a bot sprinting at ~26) | Your client saw the knockdown; the camera dropped from eye height 5.1 to 1.2 within ~0.5 s, held, and rose back during the get-up. 4 frames in the first 0.6 s jumped more than 0.3 studs (crude measure at ~15 fps). This is likely the expected correction when a remote player's hit arrives late. **Partly measured** |
| 5. Side effects | Goalies and parked shootout skaters are excluded in code. Faceoff placement resets knockdowns. No console errors. **Pass** (not run live in a match) |

**Not done:** a screenshot of a knockdown (capture came back blank), and a measured correction count. Both for the playtest.

**Playtest (2026-11-28):** "awesome, feels great." Accepted as built. Next in Phase 5 is stage 5, the first 3v3 test with real players.

## 20. Stage 5 plan: the first 3v3 test (proposed 2026-11-28)

**Goal:** six real people play full matches on a live server, and we find out what breaks and what feels wrong before Phase 6. Mostly testing, with little new code.

**Already built for 3v3 (stages 1–4):**
- Up to 3 per team, auto-balanced. Three faceoff spots per side. Mid-match joins appear at `JoinSpot`. The match is called off if a team empties.
- The shootout rotates through each team's roster. The stats board has one row per skater.
- Dev keys and remotes (F3, F4, `DevTestHarness`) exist only in Studio. R (practice puck) works only outside a match.
- Phase 4 measured the server at 60 Hz with 1 player + 5 bots (avg 16.66 ms, physics 1.13 ms).
- Server Authority has been fully released since 2026-07-09, so a published copy runs the same netcode as Studio.

**Never tested:**
- 6 real clients at once.
- The client's frame cost with 8 skaters (6 players + 2 goalies). Every client simulates and re-simulates all of them.
- A full roster through faceoffs, the shootout and the board.
- A real (non-Studio) server: real ping spread and real machines.

### 20.1 Step A: pre-flight in Studio (me, no new features)
1. **Full roster:** me (one client) + 5 scripted bots, 3v3, plus both goalies, with short periods.
   - Check the faceoff spots (3 per side, clear of the goalies), the board (6 rows), and the shootout rotation over 3 shooters per team (a forced tie).
2. **Joins and leaves:** a bot leaves mid-match (3v2 carries on); a team empties (called off); a 7th joins.
   - Today the 7th joins the smaller team (4v3, with a warning in the log).
3. **Load, a scrum around my skater:** all 5 bots skate and sweep their sticks around the puck for 30 s at ~120 ms. Measured:
   - corrections per second on the puck and on my skater;
   - simulation ms per frame on the client;
   - kbps received by the client;
   - server step time.
   - **Limit:** bots are driven from the server like remote players, so this is close to 5 remote humans. It doesn't measure a weak laptop.
4. **Optional:** Studio Test → Clients and Servers with 3–4 clients, to confirm nothing breaks with several real clients. They all run on one PC, so the frame rates there mean nothing.

### 20.2 Step B: test instruments (small, Q69)
- **A net-stats line** in the debug overlay: fps, ping, simulation ms per frame, and kbps in.
  - It also shows corrections per minute and their size, for your skater, the puck and others. `RunService.Misprediction` is plugin-only, but `CorrectionSmoothing` already hooks `RunService.Rollback` and measures each correction, so it can count them.
- **In live servers the overlay starts hidden.** Today it shows for everyone. A key toggles it.
- **An end-of-match report:** each client sends its averages once to the server through one rate-limited RemoteEvent.
  - The server only prints them. Gameplay never uses them.
  - You copy the server log from the Developer Console (F9 → Server) and paste it here, so I read numbers rather than "it felt laggy".

### 20.3 Step C: the live test (you + 5 testers, Q68)
- **Publish a private test copy** (your action; I don't publish).
  - Access: you and the invited testers only.
  - Max players per server: 6 (Q71).
- **Plan for the session:** 2–3 full matches, the format unchanged (Q70). After each match, a 1-minute chat on:
  - Did anyone see the puck or players jump?
  - Were puck battles and faceoffs fair?
  - How did the goalies, checking and knockdowns feel?
  - Downtime between goals, and the match length.
- **Afterwards:** I read the log, write the results as §21, and list fixes ranked by how much they hurt play.

### 20.4 Checks
10. **Roster:** in a 3v3 the faceoff spots, board, shootout rotation, joins and leaves all behave as in step A, with no console errors.
11. **Load:** with 8 skaters, the server holds 60 Hz. The client's simulation cost and corrections in a scrum get reported (no pass mark yet: this sets the baseline).
12. **Live:** a full match on a published server with 6 people finishes normally. The per-client reports arrive in the server log.

### 20.5 Risks
- **Weak machines:** each client re-simulates up to 8 skaters plus the puck after every correction. A low-end laptop could drop frames in scrums. The report shows it per tester.
- **Ping spread:** we designed for up to 150 ms. A tester far away will see more corrections.
- **Fewer than 6 testers:** the same rules run 2v2 or 3v2. There are no field bots (not planned).
- **No lobby or matchmaking yet** (Phase 6): everyone joins the one rink.

### 20.6 Questions (answered 2026-11-28)
- **Q68. Testers: ANSWERED.** A private published copy with friends, after my Studio pre-flight.
- **Q69. Test instruments: ANSWERED, build them.** Net-stats line, overlay hidden in live, end-of-match report in the server log.
- **Q70. Match format: ANSWERED, shortened for the test:** 3 × 2 min (`Config.Match.PeriodLength` 120 for the test; the design stays 3 × 3 min, and it goes back to 180 afterwards).
- **Q71. Players 7+: ANSWERED.** The test server's max players is set to 6 (a setting on the published copy, no code).

## 21. Stage 5 step A results: Studio pre-flight (measured 2026-11-28)

One client (me, via MCP) + 5 scripted bots + both goalies, network simulator at ~122 ms ping (55 ms each way, ±10 jitter, 0.5% loss). No code changed.

| Check | Result |
|---|---|
| Roster: faceoff spots | 3 per side at (∓5, 0), (∓12, ±14); the two centers 10 studs apart, both goalies in their creases (x = ±74). **Pass** |
| Roster: flow and board | 3 × 15 s periods with 3 s intermissions: each period ran exactly 15.0 s, then the 0–0 tie went to the shootout. The board had 6 rows (3 Home, 3 Away; goalies not listed). **Pass** |
| Roster: shootout rotation | Home H2 → H3 → me → H2, Away A1 → A2 → A3 → A1. 3 rounds of misses, then sudden death: Home missed, Away scored → End, Away wins 0–1 (SO). The next match then started by itself. **Pass** |
| Leave mid-match | A3 left during Live: play went on 3v2, and A3's board row was marked Left. **Pass** |
| Join mid-match | A new bot joined Away (the smaller team) at the join spot (30, −6). **Pass** |
| 7th skater | Joined Home (4v3) with the expected warning in the log. In the live test, max players 6 prevents it (Q71). **As designed** |
| Team empties | Away went to 0: the match was called off (Waiting) and both goalies were removed. **Pass** |
| Console | No errors in any run. |

**Load (check 11 baseline): a 5-bot scrum around my skater and the puck, 8 skaters in all.**

| | Run 1 (30 s, sprinting) | Run 2 (25 s, no sprint, no puck resets) |
|---|---|---|
| Server | 60.2 Hz, worst frame gap 23 ms, physics 1.18 ms per step | (not re-measured) |
| Client rollbacks | 13.3 / s | 11.7 / s |
| My skater's corrections (> 0.05 studs) | 0 (knocked down and slid ~45 studs, all predicted) | 14, avg 0.16, max 0.32 studs (body contact with remote bots) |
| Puck corrections | (mixed with my test resets) | 1.6 / s, median 0.17 studs; 6 over 1 stud, 2 over 3 studs (max 11.8, right after a remote bot hit it at ~80 studs/s) |
| Other skaters' corrections | 989 in 24 s over 7 skaters, avg 0.21, max 1.50 studs | — |

- The bots change input every 0.1 s and pile into each other far more than people would (all 5 hit the 3 s knockdown cap). So this is close to a worst case for remote corrections.
- **The big puck snaps happen when a remote player hits it hard.** At 120 ms the puck is ~10 studs on by the time your client learns of the hit. That's the known limit of prediction (MULTIPLAYER_PLAN.md), not a new bug.
- **Not measurable in Studio:** client frame rate (the background Studio window runs at 15 fps) and bandwidth (`Stats.DataReceiveKbps` reads 0 on a local server). Step B reports both from real machines.

## 22. Stage 5 step B results: test instruments (built and tested 2026-11-28)

**Built** (Studio and /scripts identical):
- `StarterPlayerScripts/NetStats` (new module): fps, ping (`Player:GetNetworkPing`, round trip), data received (`Stats.DataReceiveKbps`) and rollbacks per second. On rollback frames it also measures each correction for your skater, the puck and other skaters: the jump from where the last drawn position plus velocity said it would be, counted if over 0.05 studs.
  - Corrections are counted only in Live play and practice, because faceoffs, goals and the shootout teleport on purpose.
  - At the end screen it sends the match averages once.
- `ServerScriptService/NetReport` (new): makes the `NetReport` RemoteEvent and prints one `[NetReport]` line per client, plus a server line for each match (seconds, players, Hz, worst frame gap, physics ms per step, score).
  - It also notes when a match is called off.
  - Payloads are validated (table, finite numbers clamped, a fixed device list) and limited to one per player per 20 s. Gameplay never reads them.
- `DebugOverlay`: two net lines (the last 10 s). F1 shows or hides it. It starts hidden on live servers with a one-line hint ("F1 controls + net stats"), and shown in Studio.
- `Config.Match.PeriodLength` 180 → **120 for the test** (Q70). Put it back to 180 afterwards.

**Tested** (one client + 2 bots, 2 × 8 s periods, ~122 ms):
- End of the match: both lines printed:
  `[NetReport] match 1 | server | 38 s | 1 players | 60.0 Hz (worst gap 19 ms) | physics 0.96 ms/step | Home 1-0`
  `[NetReport] match 1 | BaconKing2272 (keyboard) | 36 s | 16 fps (worst second 15) | ping 122 ms (max 124) | in 0.0 kbps | rollbacks 0.2/s | fixes/min: you 0.0 ...`
- The overlay showed the net lines. F1 (sent as a real key press) hid it and showed the hint.
- Bad reports: a string was dropped; two more within 20 s were dropped; NaN / infinity / a junk device string printed as −1 / 1000000 / "?", with no error.
- **Not testable in Studio:** the hidden-by-default overlay on live servers (Studio always counts as Studio), and kbps (0 on a local server). Both show in step C.

## 23. Stage 5 step C: the live test (your part)

1. **Save and publish** this place (File → Publish to Roblox), so the live servers run the new scripts.
2. **On the Creator Hub, in the experience's settings:**
   - Set **Server Size (max players) to 6** (Q71).
   - Set access so only you and your testers can join. Check what the current access options allow for inviting friends.
3. **Play 2–3 matches** (3 × 2 min). After each match, ask the testers:
   - Did the puck or any players jump?
   - Were puck battles and faceoffs fair?
   - How did the goalies, checking and knockdowns feel?
   - What about the downtime between goals, and the match length?
4. **Collect the logs.** After the last match (before the server closes), open the Developer Console (F9) → **Server** tab and copy every `[NetReport]` line. Paste them here with the testers' comments.
   - The client tab (F9 → Client) also helps if anyone saw errors.
5. Afterwards I write the results as §24, rank the fixes, and put `PeriodLength` back to 180.

## 24. Live lag investigation and plan: our own input delivery (2026-11-28)

**What you saw:** on the published game, alone, at 6–11 ms ping: "jittery, stick shakes when I move it, movement sometimes off (turns too much)". Studio felt fine.

**What we measured** (F1 overlay, built for this):

| Test | Result | So |
|---|---|---|
| Frame rate capped at 60 | still buggy | not the 60 Hz sim vs 121 fps display |
| Standing still | 0 rollbacks | — |
| Server health | 60 sim steps/s, worst frame ~18 ms | the live server keeps up |
| Hold W+D in a circle, no mouse | **0 rollbacks** at full speed | server and client calculate identically (no math differences) |
| Skating and moving the stick | 4–9 rollbacks/s, all on your own skater and stick | corrections come **only with changing inputs** |
| Aim fired inside the sim step vs from the render loop | sim felt a bit better, both buggy | not our firing timing |
| Smoothing your own corrections (F6) | on felt better, still buggy | hides small ones only |
| Input timing probe | **25–53% of input updates late, spikes of 12–32 frames** | your inputs reach the server late or get dropped |
| Aim sent 60 / 30 / 20 times a second (F8) | no real difference | not caused by how often the aim changes |

**Known problem:** on the Roblox DevForum, staff acknowledged a live Server Authority input "desyncing / lag" bug (July 2026) and shipped a partial fix in version 732; reporters said it about halved the problem. A developer's advice thread from the live beta says InputActions are "not reliable" and recommends **your own input buffer** plus **a fixed input delay** ([desync thread](https://devforum.roblox.com/t/server-authority-desyncing-lag/4732579), [advice thread](https://devforum.roblox.com/t/server-authority-client-beta-was-a-damn-nightmare-heres-some-advice/4712758)).

### 24.1 Proposal: send inputs ourselves, with redundancy and a small fixed delay

- **Every simulation step, your client records its input** for that frame (move, flags, aim, blade) in a short history, tagged with the frame number.
- **Each step it sends the last ~10 frames of that history** to the server in one `UnreliableRemoteEvent` message. A lost or late message doesn't matter: the next one carries the same frames again.
- **The server keeps a per-player buffer by frame,** cleaned (`SkaterInput.clean`) exactly as today, never trusting the values.
- **Both machines apply the input from D frames ago** (`Config.Input.Delay`, start at **2 frames = 33 ms**). Inside the simulation:
  - your client uses its own history at frame − D;
  - the server uses its buffer at frame − D, so an input has D extra frames to arrive before it's needed.
  - If it still hasn't arrived, the server keeps the last one (a correction, as today).
- **Everything after that is unchanged:** the input goes into the skater's input attributes (`SkaterInput.write`), so other players, bots and goalies work as now.
- InputActions stay as the way the client *reads* keys and mouse. Only their delivery to the server is replaced.
- **The probe becomes exact:** the server knows each frame's arrival time, so the overlay can show how early or late your inputs arrive, and how often a frame was missing when needed.

### 24.2 Costs and risks

- **Input delay:** everything you do takes effect D frames later (33 ms at 2). That's well below a typical 60–100 ms online ping, and it's the same for everyone. You judge the feel; D is one Config number.
- **Bandwidth:** about 10 frames × ~20 bytes × 60/s ≈ 12 KB/s per player upstream. Fine for 6 players.
- **Cheating:** no new risk. The server still cleans every value and ignores frames outside a small window around its own frame, so a client can't rewrite the past.
- **It may not fix everything:** spikes of 30 frames (0.5 s) would still be missed with D = 2, but redundancy covers dropped updates. The exact probe tells us what's left.
- **Bigger change than the last few:** it touches input handling in the shared simulation and the stick controller. Test toggles from this investigation (F6, F8, `InputStamp`) get removed or folded in.

### 24.3 Questions

- **Q72.** Build our own input delivery as above? (Recommended: yes.)
- **Q73.** Starting input delay: 2 frames (33 ms, recommended), 1 (17 ms, less slack), or 3 (50 ms, more slack)?

### 24.4 Answers and build (2026-11-28)

- **Q72: build it,** with an `UnreliableRemoteEvent` under its 1000-byte limit and a toggle to compare live. Your request "my own input instant, only the server late" can't work: client and server must use the same input on the same frame, or every input change is a correction. Agreed instead: **D = 0** (Q73 revised). Your input stays instant, the server uses it on the same frame, and the repeats recover dropped updates. D is one Config number if late arrivals remain.
- **Built** (Studio and /scripts identical):
  - `Simulation/InputNet` (new): client history, packed messages (5 + 10 bytes a frame; 10 frames = 105 bytes, ~6 KB/s), server buffer by frame (cleaned, used frames locked, ±120-frame window), repeat-last on a miss, stats.
  - `Simulation` (init): players' inputs come from InputNet when the skater's Root has `OwnInput`.
  - `SkaterInput.flags` (new helper). `PlayerSetup`: `OwnInput` from `Config.Input.OwnDelivery` (true).
  - `Config.Input`: `OwnDelivery`, `Delay` 0, `SendFrames` 10.
  - **F8** asks the server to flip `OwnInput`, so both sides switch on the same frame (F9 is Roblox's console). The aim-rate test is removed; the aim is always fired inside the step.
  - Overlay line `inputs delivery OWN/roblox (F8)`: missed % and the worst arrival margin (own), or the probe's late % (roblox). `NetReport` publishes `Miss_<UserId>`.
- **Tested in Studio** (~16 ms ping): skating and stick through InputNet, 103 studs of skating, rollbacks 0.1/s, **missed 0%, inputs arrive 2 frames early**; F8 to roblox and back works; no errors. Not tested: junk messages to the remote (validated in code), a full match with bots and goalies (their input path is unchanged).

### 24.5 Cause found, Studio comparison, cleanup (2026-11-28)

**Cause: your wifi.** On a different wifi the published game ran smoothly, with 0% late inputs in **both** modes (OWN and roblox). So the bad connection was dropping or bunching up packets: 6–11 ms ping, yet 25–53% of inputs arrived late. Neither our code nor Roblox's delivery was the cause.

**Studio comparison** (your decision: keep InputNet and F8 either way until the 3v3 test). I drove the skating and stick by script, in circles of varying radius at ~23 studs/s with the aim moving every frame. Each condition ran 20–30 s per mode, read from the F1 overlay in 10 s windows.
- Delay 30 ms each way, 0.5% loss both ways. That's the simulator's maximum: it can't reproduce heavy loss, so jitter is the lever.
- The Studio client ran at 16 fps (background window).

| Jitter (each way) | Mode | Rollbacks/s | Your fixes/min (stick, max) | Turn fixes/min (max) | Inputs |
|---|---|---|---|---|---|
| ±60 ms | OWN | 0.0 | 0 | 0 | missed 0% |
| ±60 ms | roblox | 0.0–0.1 | 0–6 (0.20 studs) | 0 | probe late 0% |
| ±150 ms | OWN | 0.2–1.0 | 12–36 (0.31) | 0–12 (2.0°) | missed 2–5%, up to 4 frames late |
| ±150 ms | roblox | 0.6–1.1 | 18–42 (0.33) | 0 | probe late 0–2% |
| ±300 ms | OWN | 2.5–4.0 | 96–186 (2.81) | 30–84 (19.7°) | missed 21–50%, up to 12 frames late |
| ±300 ms | roblox | 3.5–5.9 | 126–252 (3.36) | 36–186 (18.1°) | probe late 15–62% |

- **Mild to moderate jitter: a tie.** Corrections were small (under 0.35 studs) either way.
- **Heavy jitter: OWN is ~30–40% better** on rollbacks and stick fixes, with clearly fewer turn fixes. The roblox run at ±300 looks like your live numbers on the bad wifi (late 25–53%, 4–9 rollbacks/s).
- OWN's remaining misses are inputs that arrive after their frame. With `Config.Input.Delay` 0 there's no slack; D = 1–2 would absorb a few frames, at 17–33 ms of input delay. That's not proposed now, only if the 3v3 test shows a need.
- **Limits:** one run per condition, in a simulator capped at 0.5% loss, on a single client. It points the right way, but it's no proof for real bad wifi.

**Cleanup** (Studio and /scripts identical):
- **Removed:** the F6 smoothing toggle and the `OwnSmoothing` attribute. Your own view and stick are now always smoothed (`CameraController`, `StickVisuals`).
- **Removed:** the InputStamp probe (`PlayerSetup`, `StickInputController`, `NetReport`, `Config.NetProbe`). The overlay's roblox line now shows only the mode; compare the two by rollbacks and fixes.
- **Kept until the 3v3 test:** InputNet, F8, and `Miss_<UserId>` in the overlay.
- **Studio network simulator restored** to 55 ms ±10 each way, 0.5% loss.
- **Tested** (55 ms ±10): skating and stick on OWN: 0 rollbacks, missed 0%, inputs arrive 2 frames early. A real F8 key press switched to roblox, with one small stick fix at the switch. No InputStamp action exists any more, and there were no console errors.
- **Still to do:** `PeriodLength` stays 120 for the 3v3 test, then goes back to 180. **Done 2026-12-22: back to 180.**

## 25. First live 1v1 playtest: fixes (2026-11-29)

**Playtest** (published, you + one tester, 1v1): smooth, 0% late inputs in both input modes, "a lot of fun". Five issues were found. Your answers: knockdowns from **20**, backward sprint **17**, **strand netting**.

| Issue | Cause | Fix |
|---|---|---|
| The net looked buggy (bad polygons) | 6 see-through panels (55%) overlapping at their edges. Roblox draws overlapping transparent parts badly: flicker, wrong order. | The panels are now invisible walls (skaters and sticks still bump into them). The look is a grid of thin white strands, ~0.35 studs apart: 94 per goal, no collision, no raycasts. `RinkBuilder.buildGoals(cfg)` rebuilds only the goals. |
| The puck could be pinched through the back and sides of the net | Stick contact rewrites the puck's start position to land where the blade pushed it, and the goal sweep started from that made-up point. When a blade pressed the puck into the net, the start and end could both be past the thin net (0.1 thick, puck radius 0.25). The puck was then pushed out the nearest way: the far side. | `Simulation` saves the puck's real position before stick contact. `PuckRink.step(puck, dt, before)` sweeps the goals from there. Steps where no stick touched the puck are unchanged. |
| Knockdowns too easy | `Config.Checking.HitSpeed` 15 | **20** (`FullSpeed` stays 28) |
| Going backwards sometimes didn't start right away | Edge grip turns bled-off sideways speed into forward speed. At forward speed exactly 0 it always went *forward*. After a turn, S braked to 0, the slide pushed forward again, and backwards only started once the slide died out (up to ~1 s). | At a standstill the carried speed goes the way you're pushing (S = backwards). |
| No backward sprint | Sprint needed W | Shift + S sprints backwards: `Config.Skater.BackwardSprintMaxSpeed` **17**, the same thrust boost (×1.4) and stamina cost. Over top speed after it ends, it eases down at `OverSpeedDecel` (4 studs/s²), as forwards does. The sprint FOV kick shows going backwards too. |

S while moving forward still **brakes first** (~0.7 s from 17 studs/s) before you go backwards. That's by design, not this bug.

**Tests** (Studio and /scripts identical; network simulator 55 ms ±10, 0.5% loss):
- **Net look:** screenshots from the slot and from player height. A clean grid, no flicker.
- **Pinch:** a puck resting against the outside of the side net, with a stick result shoved 0.3 or 0.6 studs past it. Old code: came out **inside** the net. New: stays outside and stops against the net (speed into it 0). The same through the back: old inside, new stays behind. A push that ends outside the net is the same in both.
- **Backwards after a turn:** W+D for 1.5 s (sliding sideways at 6.6 studs/s), then S: from 18.1 forward to backwards in 0.80 s, just the brake time. A straight baseline from 17.2 took 0.72 s.
- **Backward sprint:** reached 16.8 studs/s and used the full stamina bar in 4 s. Then it eased down at 4 studs/s² while still holding S.
- **Knockdown threshold** (the check run directly): 15 / 19.5 into a still player = no knockdown. 20.5 and 23 = the hit player goes down. Head-on 10.5 + 10.5 = both down; 9 + 9 = neither.
- No console errors.
- **Not tested live:** a real stick pinching the puck on the net (the test drives the same code path with the stick's result), and how 20 feels in a game.

**Shootout start (added the same day, before your retest):** the shooter started 3 studs behind the center dot. At the starting aim the blade is 4.9 studs out, so it began about 2 studs *past* the puck, with the puck sitting between skates and blade. `Config.Shootout.ShooterBehind` 3 → **8**: the blade now starts 3.1 studs behind the puck (measured for both teams), and even full reach (6.5) can't touch the puck until you move. No console errors.

## 26. Puck replay camera, no crease faceoff (2026-12-22)

**Crease rule off (replaces Q52):** `Config.Goalie.CreaseStallTime` = 0, so a puck sitting in a crease stays in play. Above 0 turns the rule back on.

**Puck camera (replaces Q54 A):** `StarterPlayerScripts.ReplayCamera` (new) plans the whole path before playback, since the play is already recorded. `ReplayController` plays it.
- Follows the shooter from behind and to one side, 17 studs back, looking between them and the puck. It always faces the net they attack, so stickhandling doesn't swing it around. (User, after the first version flew right behind the puck: too close and jerky.)
- The shooter is the scoring team's last blade at the puck. Once it leaves their stick, the camera glides over to the puck in 0.7 s and follows it to the net. With no shooter found, it follows the puck all the way.
- It stays inside the boards and above a net rather than in it. Bodies and sticks between it and the puck fade (not the shooter's, unless right at the camera).
- Extras: a zoom snap on the first moment, a trail in the scoring team's color, movie bars, soft background.
- The trail is made of solid parts: a Trail object nearly disappears behind the ice's see-through shine layer.
- **Stick fix:** the hosel (where blade meets shaft) is bent by a bone. Replays copied it without its bones, so it stayed at one fixed angle and looked disconnected. The bone's pose is now recorded and played back.
- Settings: `Config.Replay.Camera`, `Trail`, `Bars`, `Blur`. Length and slow motion are unchanged (Q55).

**Tested** with a bot skating in, the puck nudged by its blade, then a scripted shot: no console errors, puck always in view, top camera speed 26 studs/s (the first version: 74). A puck left in the crease for 6 s stayed in play. **Not tested:** a goal by a real player, a one-timer or rebound, the shootout winner's replay.

## Smooth drawing above 60 fps (2026-12-23)
**Seen:** jitter on the published game at 120 fps. A first version helped, but the user still saw the stick doubled while turning, and 60 fps was still smoother.

**Cause:** the simulation takes 60 steps a second, but the physics moves parts in quarters of a step (measured in Studio), so above 60 fps a frame can fall inside a step. Two things went wrong:
- Frames showed uneven amounts of movement. The first version assumed whole steps.
- The stick had moved partway through a step, while the view had already turned the whole step (`Heading` changes once a step). In the simulated test that put the stick up to 0.11 studs off in the view.

**Fix (drawing only, `CorrectionSmoothing`):** above 75 fps, the view, sticks, pucks and skaters are drawn a few milliseconds behind the physics, in between the last few poses, on one shared clock. The view turns by the same share of the step as the physics (`stepShare`). Below 66 fps the newest pose is drawn as before. Big jumps (R, faceoffs) aren't drawn in between.

**Tested:** the real module on a made-up clock with quarter steps, 75 to 360 fps: even movement, stick within 0.0005 studs of its place in the view, normally about 4 ms behind. In Studio (60 fps only): forced on with uneven frames, the stick stayed steady in the view while turning; with normal settings a bot match, goal and replay ran as usual. **User, on the published game:** smooth at 120 and 240 fps.

The temporary F6 comparison key was removed after that test. If jitter comes back only at high fps with a high ping, look at the [reported Roblox issue](https://devforum.roblox.com/t/server-authority-mispredictions-scale-with-client-fps-under-high-latency/4739385) with server corrections.

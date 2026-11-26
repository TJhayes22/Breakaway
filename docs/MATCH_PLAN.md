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
- **Two teams, Home and Away,** auto-balanced as players join. Team colors on the skater bodies: Home blue, Away red (Q41).
- **A match state machine on the server:** `Waiting → Faceoff → Live → Goal → Faceoff → ... → End`.
  - **Waiting:** fewer than one player per team (Q42).
  - **Faceoff:** players placed in faceoff positions, short frozen countdown, puck dropped.
  - **Live:** the clock runs.
  - **Goal:** a short celebration, then a faceoff at center.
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
  - Everyone is frozen for a short countdown.
  - The puck drops at the center dot.
  - The two centers battle for it with their sticks. That's just our normal stick-puck physics, no special faceoff minigame.
- These are server teleports: one correction each, drawn as a snap (above the smoothing cap), which is right for a reset.

### 2.4 AI goalies (Q39)
- **Every team gets a goalie: a bot skater** built by `SkaterFactory`, run by a new `BotBrain` brain, `"Goalie"`, on the server only. To clients it's just another remote skater, already handled by Phase 4.
- **Positioning:** stays in its crease, on the line between the puck and the middle of its net, and squares up to the puck. When the puck is shot toward the net, it reacts after a short **reaction time** and moves to where the puck will cross the goal line.
- **Saves come from real physics:** its body hitbox and stick block the puck, so rebounds happen naturally.
- **It's beatable on purpose:** reaction time, lateral speed and positioning error are Config knobs ("difficulty").
- **Movement (Q39):** skating physics (turn with A/D, thrust forward) can't shuffle sideways the way a goalie must. Proposed: goalies get their own movement mode in `SkaterSim`. Inside the crease they can slide in any direction at a capped speed and acceleration, still a physics body driven by the simulation (so prediction keeps working).

### 2.5 Checking (Q40)
- **Bodies already collide.** Proposed first version: a **hard hit** (relative speed into another skater above a threshold) makes the hit player **stumble** for a moment (short loss of thrust, wider turns).
- **No knockdowns yet.** Everything happens inside the simulation, so it's predicted like the rest.

## 3. Stages

1. **Teams, match flow, goals, faceoffs, HUD,** without goalies. Testable with you plus bots.
2. **AI goalies:** movement mode and brain, measured save rates against scripted shots.
3. **Checking:** stumble on hard hits.
4. **First 3v3 test:** you plus testers (bots fill nothing on the field; field AI isn't planned). Smaller matches (1v1, 2v2) run with the same rules.

## 4. Acceptance checks

**Stage 1**
1. **Goals:** scripted shots
   - 20 that fully cross the line between the posts **count**;
   - 20 that hit a post, the crossbar or the outside of the net, or stop on the line, **don't**.
   Each goal counts once and for the right team.
2. **Flow:** a full match runs Waiting → Faceoff → Live → Goal → Faceoff → End by itself: clock correct (±0.1 s), score correct, back to Waiting after the end.
3. **Faceoffs:** players and puck reset to the right spots. Frozen players can't move or swing until the drop; then play resumes with 0 corrections of your own skater beyond the teleport.
4. **Server authority:** a client changing its local copy of the score, clock or state changes nothing on the server.

**Stage 2**
5. **Positioning:** the goalie stays in its crease and tracks the puck's lateral position (measured error).
6. **Save rate:** against 50 scripted shots from the slot at 3 difficulty settings: save rates reported, e.g. aiming for ~60–75% from medium range on "normal". Corners and rebounds beat it.
7. **Prediction:** the goalie corrects only when its brain changes its plan (like any remote player), with no extra corrections.

**Stage 3**
8. **Checking:** a hit above the threshold stumbles the target for the set time. Gentle bumps don't. No extra corrections.

## 5. Risks and limitations

- **Goalie AI is the biggest unknown:** too good is frustrating, too weak is pointless. Knobs plus your playtest. It won't make "smart" plays (no poke checks or puck handling) in the first version.
- **Faceoff fairness depends on ping:** your client learns the drop a ping late. A short countdown both players can see helps, and the drop happens on the server at a fixed time.
- **Matches need people:** without field AI, a real 3v3 needs 6 humans. Smaller matches are supported for testing.
- **No lobby or matchmaking yet** (Phase 6): matches run in this place; anyone who joins is put on a team.

## 6. Questions

- **Q37. Match format:** one **4-minute period** with a running clock that pauses during goal celebrations and faceoff countdowns? If tied at the end: **sudden-death overtime** (next goal wins, up to 2 min, then a tie)?
- **Q38. Faceoffs:** center-ice faceoff after every goal and at the start, with a **1.5 s frozen countdown**, then the puck drops and the centers battle (no special minigame)? Celebration after a goal: ~3 s?
- **Q39. Goalies:**
  - **Body:** same body as skaters, or a **wider goalie hitbox** (e.g. 1.5× wide, it's AI so no fairness issue)?
  - **Movement:** OK for goalies to have their own crease movement (slide in any direction), unlike field skaters?
  - **Difficulty:** start at "decent but beatable"?
- **Q40. Checking:** first version = stumble on hard hits (no knockdowns). Or skip checking until later?
- **Q41. Team look:** Home blue, Away red on skater bodies? Also tint the stick, or keep sticks as each player's chosen skin?
- **Q42. Starting a match:** start automatically once each team has ≥1 player (1v1, 2v2, 3v3), with up to 3 per team? Plus a Studio-only key to start a match with bots for testing?

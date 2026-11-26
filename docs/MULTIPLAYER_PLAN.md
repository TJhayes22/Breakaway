# Phase 4: Multiplayer (plan, 2026-11-25)

**Goal (CLAUDE.md Phase 4):**
- Several players skate, handle and fight for the puck at realistic ping (50–150 ms).
- Every player's own controls stay instant.
- Puck battles look and feel fair.
- The server stays the only authority (no client can move the puck or another player).

Built on Server Authority (decided in Milestone 0). Sources: Roblox docs ["Server authority"](https://create.roblox.com/docs/projects/server-authority) and ["Server authority techniques"](https://create.roblox.com/docs/projects/server-authority/techniques) (fetched 2026-11-25).

## 1. What happens today

- **Your own skater, stick and the puck** are simulated on your client (predicted) and on the server. Measured repeatedly: 0 corrections for your own skating, stick and puck handling at ~120 ms.
- **Other players' skaters are NOT in your simulation.**
  - `Simulation.registerSkater` skips them on the client ("forwarding their inputs is Milestone 5").
  - Roblox doesn't send other players' inputs to clients by default, so you see their skaters, sticks and bodies where the server last said, which is **in the past** by about your ping plus buffering.
- **The puck is predicted without the other players' sticks.**
  - When someone else touches the puck, your client didn't see it coming, so the puck **snaps** to where the server says (a correction and resimulation).
  - Their stick is also drawn a beat behind, so the puck can look like it's hit before their stick visually arrives.
- **Never tested:** two players contesting the puck at all.

## 2. Options

| | What | Good | Bad |
|---|---|---|---|
| **A. Leave the default** | Others render in the past; the puck corrects whenever they touch it. Hide some of it with puck smoothing. | Least work. Others never mispredict. | The puck and other players' sticks disagree visually by your ping. Every touch by someone else is a snap. Puck battles, the heart of the game, feel worst. |
| **B. Forward inputs (recommended)** | The server copies every player's inputs into attributes on their skater (the [documented technique](https://create.roblox.com/docs/projects/server-authority/techniques#predicting-other-player-inputs), used by Roblox's Racing template). Every client simulates **all** skaters with the latest inputs it has. | Other skaters and sticks are drawn where they are **now** (best guess), in the same world as the predicted puck. A touch by someone else is predicted when their input is steady. | When another player changes input, you learn of it a ping late, so their skater/stick and possibly the puck correct a little. Needs visual smoothing of other players and the puck. More client CPU (6 skaters + resimulation). |
| **C. Hand puck ownership to the nearest player** | Classic Roblox approach. | Smooth for the puck carrier. | Breaks server authority (the client controls the puck: exploitable), and handoffs hitch exactly during battles. Rejected in the research (§5.2). |

**Recommendation: B, plus visual smoothing.** It's Roblox's intended path for physics sports games, and it keeps the puck, sticks and skaters in one consistent world.

## 3. Proposal (option B)

### 3.1 Inputs in attributes
- Each skater root carries its current inputs as attributes: move, sprint, carve, jump, hard stop, aim and blade steps.
- **The server** writes them every step for every player, from the same cleaned-up inputs it uses now (`readInput`, clamped).
- **Your client** writes its own (prediction), so it never waits for itself.
- **Every client and the server simulate every skater** from those attributes. Another player's attributes reach you about a ping late. Until they change, your client keeps using the last values it saw (extrapolation).
- **Security unchanged:** only the server's attributes count. A client can only affect its own skater through its own inputs, which the server clamps as today.

### 3.2 A test bot ("remote player" without a second client)
- A **server-driven skater** with no player behind it, steered by inputs the server writes into the same attributes. To your client it is exactly like a remote human: its inputs reach you a ping late.
- This lets me test contests automatically with MCP (today only one client can be driven).
- The same mechanism becomes the **AI goalies** in Phase 5.

### 3.3 Visual smoothing
- **Other players' sticks:** the look layer (`StickVisuals`) eases toward the simulated stick instead of snapping when a correction moves it more than a small threshold.
- **The puck:** a look-only puck drawn over the real one, like the stick (Roblox's [position smoothing](https://create.roblox.com/docs/projects/server-authority/techniques#position-smoothing) technique, as in the Soccer template). It sits exactly on the real puck normally, and **only eases** (~0.1 s) when a correction makes the real puck jump.
- **Your own stick and skater are not smoothed** (no lag added to your controls).
- **This is visual vs. physical (Q33):** during a smoothed catch-up the drawn puck is briefly a little off the real one. Collisions always use the real puck.

### 3.4 Not in this phase
- Visible bodies for other players are still just the collider box (a body rig comes later).
- Body checking is Phase 5. Skaters already bump through Roblox physics, which gets measured here.

## 4. Stages

1. **Baseline with the bot:** add the bot, keep today's networking, and measure what you'd see now. Puck corrections when the bot touches the puck, how far behind the bot appears, and battles at 50 / 120 / 150 ms.
2. **Input forwarding:** attributes, all skaters simulated everywhere. Re-measure the same series.
3. **Smoothing:** the puck look and smoothing for other sticks. Re-measure what you see: size and frequency of visible jumps.
4. **Real two-player test (you):** two clients in Studio (Test → Clients and Servers, 2 players) or a published test place with a friend, at simulated ping. Your feel verdict.

## 5. Acceptance checks

1. **Own controls unchanged:** your own skater, stick and puck carry still show 0 corrections when nobody else is near, at 120 ms.
2. **Steady remote player:** with the bot skating or carrying the puck with steady inputs, at 120 ms, there are no corrections on its skater or the puck (prediction matches).
3. **Remote input changes:** when the bot changes input (turns, swings the stick), its skater and stick correct by a measured, small amount, settling within ~0.1 s visually after smoothing. Numbers reported at 50/120/150 ms.
4. **Puck battles:** in a scripted bot-vs-you contest (both sticks on the puck), the server result is the only result (no client can win a battle the server didn't). The visible puck never teleports more than ~0.3 studs in one frame after smoothing. Correction rate reported.
5. **Server cost:** step time with 6 skaters (1 human + 5 bots) is reported, and the server stays at 60 Hz.
6. **Security:** a client writing another skater's input attributes changes nothing on the server.

## 6. Risks and limitations

- **Mouse aim changes every frame,** so another player's stick will be mispredicted often while they move it. Smoothing hides the visual snap. The puck only corrects when their stick actually reaches it. This is the main thing stage 2 measures.
- **Resimulation cost:** each correction makes your client re-run several frames for all skaters. Measured in stage 2; 6 skaters should be fine, but it's unproven.
- **Skater-vs-skater bumps** are Roblox collisions and may correct more than our own math does (we saw this with the goal). Measured; our own body contact math could come later if needed.
- **Bot ≠ human:** the bot tests the network path exactly, but not human behavior. Stage 4 is the real check.
- **Studio multi-client tests** can't be driven by me, so stage 4 needs you.

## 7. Questions (answered 2026-11-25)

- ~~Q31.~~ **Option B:** forward every player's inputs to every client, with smoothing. Puck snapping is what would make online battles feel bad.
- ~~Q32.~~ **Yes to the bot:** Studio-only for now, built to become the base for the AI goalies.
- ~~Q33.~~ **Yes to smoothing:** the drawn puck and other players' drawn sticks may ease over ~0.1 s after a correction. Collisions always use the real ones, and your own stick is never smoothed.
- ~~Q34.~~ **Design for up to 150 ms.** Above that it should still work, less smoothly.
- ~~Q35.~~ **Stage 4:** the user runs Test → Clients and Servers with 2 players in Studio first, then a friend on a private published copy.
- ~~Q36 (new, from the user).~~ **Uniform, floating hitbox.**
  - Every skater uses the same collision body, whatever their avatar. The avatar (later) is cosmetic only, with CanCollide/CanTouch/CanQuery off.
  - The body's bottom sits just above puck height, so pucks on the ice slide under skaters. Raised shots and saucer passes still hit the body, which keeps the hop-to-block (Q21).
  - Sticks keep their own collision.
  - **Answers to the user's questions:** the skater already is a custom uniform body (one `Root` box, no Humanoid, `CharacterAutoLoads` off), so uniform is already true. Identical shapes keep every client's simulation the same (nothing avatar-shaped to predict), but forwarding itself is the same work either way.

## 8. Stage 0: floating hitbox (Q36)

- `Root` keeps its size and job: it stands on the ice, skates and bumps skaters, boards and goals. It **no longer collides with the puck** (`Puck × Skaters` off).
- **New `Hitbox` part:** the body's footprint, from `Config.Skater.HitboxClearance` (0.3) above the ice to the top. Welded to `Root`, `Massless`, invisible, in the new collision group `SkaterHitbox`, which collides **only** with the puck.
- `Root` stays the assembly root (`RootPriority`), so velocities are still written through it and the whole assembly is predicted as before.
- Nothing else moves: skating, stick and camera code all key off `Root`, whose size and position don't change.
- **Checks:**
  - a puck sliding on the ice passes under a skater, standing or moving;
  - a puck at body height bounces off;
  - your own carry still shows 0 corrections.

**Stage 0 results (2026-11-25):**
- **Built:**
  - Collision group `SkaterHitbox` (collides with `Puck` only), and `Puck × Skaters` off. Set in the place, like the other groups.
  - `Config.Skater.HitboxClearance` 0.3.
  - `PlayerSetup` adds the welded, `Massless`, invisible `Hitbox` part, and gives `Root` `RootPriority` 1.
- **Measured live at 121 ms:**
  - `Root` is still the assembly root, and the assembly mass is unchanged (12.07, the Root alone).
  - A puck sliding on the ice at a standing skater, at 15 and at 40 studs/s, passes under and comes out the far side, losing only normal ice friction.
  - A puck at chest height (2.5) and a low lifted puck (0.6) both bounce back off the body.
  - 0 corrections apart from the test's own puck placements.
- **Not done:** your feel check (pucks now slide under skaters, including your own).

## 9. Stage 1 results: test bot and baseline (2026-11-25)

**Built:**
- `ServerScriptService.SkaterFactory` (new): the skater-building code moved out of `PlayerSetup`. Players, the bot and (later) goalies are built identically: Root, Hitbox, Stick, and the default stick skin.
- `ReplicatedStorage.Simulation.SkaterInput` (new): a skater's inputs as Root attributes (`InMove`, `InAim`, `InBlade`, `InFlags`). It cleans and clamps them exactly like `readInput`, and is reused for forwarding in stage 2.
- `ReplicatedStorage.Simulation.BotBrain` (new, server-only logic): each step it writes a bot's inputs. Its `"Scripted"` brain copies test commands (`CmdMove`, `CmdAim`, `CmdBlade`, `CmdFlags` on the model). The AI goalie will be another brain.
- `Simulation`:
  - Skaters can be players (InputActions) or bots (`Bot` attribute; inputs from attributes).
  - **Skaters are now stepped in a fixed order (by name),** so every machine applies stick contacts to the puck in the same order. The old dictionary order wasn't guaranteed to match between machines; that never mattered while each client simulated only its own skater.
- `DevTestHarness`: `TestSpawnBot(name, position, heading)`. `TestReset(rootPos, heading, puckPos?, skaterName?)` now picks the player's skater by default, not "the first skater."
- **Network simulator from scripts:** `settings().Network.{Inbound,Outbound}Network{MinDelayMs,JitterMs,LossPercent}` can be set by MCP. The run below used 55 ms each way, ±10 ms jitter, 0.5% loss: ping ~122 ms.

**Baseline (today's networking, bot = a remote player), measured at ~122 ms:**

| | Run A: bot skates and turns | Run B: bot pushes the puck | Run C: bot sweeps near your puck |
|---|---|---|---|
| Your client draws the bot... | ~120 ms ahead (your predicted timeline), **avg 0.57, max 1.57 studs off** | avg 0.18, max 0.57 off | avg 0.20, max 0.77 off |
| ...its stick | avg 0.78, **max 3.7 off** | avg 0.47, max 4.3 off | avg 0.95, **max 13.7 off** |
| The puck | (not touched) | **avg 0.11, max 2.16 off** while the bot pushes it | (the scripted sweep missed the puck) |
| Corrections to the bot's parts | **191 in 6 s** (in 45 of 60 tenths of a second), max jump 0.74 | 80, max jump 2.04 | 82, max jump 2.27 |
| Your own skater/stick | 0 corrections | 0 | 0 |

**What this means:**
- **Your client doesn't run the bot's simulation, but Roblox's automatic prediction still marks it "Predicted."** So your client coasts the bot along on its last velocity, and its stick (driven by our simulation only on the server) drifts badly, up to 13.7 studs, until the next correction snaps it back. That is the "past/jittery other player" problem, measured.
- **A puck pushed by another player is drawn up to ~2 studs from the truth** because your client never sees their stick touch it.
- Your own controls are unaffected (check 1 holds).

**Not measured in the baseline:**
- 50 and 150 ms. Stage 2 is measured at all three pings, and the baseline numbers above are the reference at 120.
- A clean bot-vs-you contest: the scripted sweep in run C missed the puck. Stage 2 will script it from a measured blade position.

## 10. Stage 2 results: input forwarding (2026-11-25)

**Built:**
- `Simulation`:
  - **Every machine simulates every skater.**
  - The server reads each player's InputActions and **publishes the cleaned inputs** to that skater's Root attributes (`SkaterInput.write`) inside the simulation.
  - A client reads its own InputActions and writes the same attributes for itself, so its prediction of them matches the server's.
  - Everyone else (players and bots) is driven from their published attributes (`SkaterInput.read`). Until newer values arrive the last ones are kept, and Roblox's rollback replays with the right ones.
- `SkaterInput.clean` is now used on every input path and **rounds aim/move to a 1/4096 grid**, so the value simulated and the value stored in an attribute are bit-identical on every machine.

**Measured** (bot = remote player, scripted runs repeated at three pings; network back to 55/55 ms ±10, 0.5% loss afterwards):

| | Baseline (stage 1) ~122 ms | **~57 ms** | **~121 ms** | **~160 ms** |
|---|---|---|---|---|
| A. Bot skates + turns: drawn bot off (avg / max) | 0.57 / 1.57 | 0.08 / 0.28 | 0.11 / 0.34 | 0.09 / 0.47 |
| A. its blade (avg / max) | 0.78 / 3.7 | 0.09 / 0.35 | 0.21 / 1.64 | 0.21 / 1.87 |
| A. corrections to the bot | 191 | 5 | 5 | 5 |
| B. Bot pushes the puck: puck off (avg / max) | 0.11 / 2.16 | 0.04 / 0.18 | 0.05 / 0.30 | 0.05 / 0.19 |
| B. puck corrections | — | 0 | 0 | 0 |
| B. bot's blade max off | 4.3 | 2.36 | 2.38 | 2.64 |
| **D. Battle: bot drives the puck back into your blade**: puck off (avg / max) | (not run) | 0.01 / 0.02 | 0.02 / 0.06 | 0.01 / 0.05 |
| D. puck corrections | — | 0 | 0 | 0 |
| Your own skater/stick corrections (all runs) | 0 | 0 | 0 | 0 |

- **Corrections now happen only when the other player changes input:** 5 in run A at every ping, matching its 5 input changes. Each one is a single rollback.
- **The battle ends identically every time:** the puck finishes at (2.92, 0.37) in all three runs, on the server and as drawn.
- **The remaining visible artifact is the other player's stick.** When they change aim, your client learns it a ping late, so their drawn blade can be 1.4–2.6 studs off for a moment before the correction. Stage 3's smoothing targets exactly this.
- **Check 5 (server cost):** 1 player + 5 bots, all skating and moving sticks: 301 server frames in 5 s (60 Hz held), avg 16.66 ms, worst 20 ms; physics step 1.13 ms. Client frame cost wasn't measured (Studio renders at ~15 fps in the background, so it isn't meaningful here). It's for the stage 4 human test.
- **Check 6 (security):** a client writing the bot's `InMove`/`InFlags` changed nothing on the server; the client's own copy was rolled back to the server's values.

**Checks 1, 2, 5, 6 pass.** Check 3 (small corrections on input changes) passes for the body. The stick snap is left for stage 3. Check 4 (battles, ≤0.3 studs visible puck jump) passes: max 0.06 off, 0 corrections.

## 11. Stage 3 results: smoothing (2026-11-25)

**Built (client only, look layer):**
- `StarterPlayerScripts/CorrectionSmoothing` (new module).
  - Acts **only when the engine rolled back** (`RunService.Rollback`, usable by game scripts).
  - On that frame, the jump is the difference between where a drawn object would be without the correction (last state + velocity × elapsed simulation time) and the corrected simulation. The object is drawn continuous, then the offset eases out (`Config.Smoothing.Time` 0.1 s for ~95%).
  - Real motion (swings, bounces) is never smoothed. Corrections over `MaxPuckOffset` (3) / `MaxStickOffset` (10) are drawn as is (resets, faceoffs).
  - A Studio-only test switch, workspace attribute `DevSmoothingOff`, turns it off.
- `StickVisuals`: **other players' sticks** get a smoother on the blade, and the whole drawn stick moves rigidly by its offset. **Your own stick has none** (measured: drawn blade 0.0001 studs from the physical blade).
- `PuckVisuals` (new LocalScript): a look-only puck drawn over the real one (now hidden on screen), smoothed the same way.
- `PlayerSetup`: players spawn in 6 slots 6 studs apart (`SpawnSlot`), so two players no longer start inside each other. Found while preparing stage 4.

**Measured** at ~121 ms with the bot (run 1: skating with big stick sweeps; run 2: pushing the puck), smoothing off vs on:

| | Off | On |
|---|---|---|
| Bot stick, frame of a correction (simulated jump up to 7.85–8.42 / 2.41–2.43 studs) | drawn jumps **8.31 / 2.37** | drawn moves **0.02 / 0.01** (continuous) |
| ...the frames after (the ease) | — | up to 6.51 / 2.07 per frame **at the ~15 fps Studio renders in the background**. At 60 fps the same 0.1 s ease spreads over ~6 frames (~39%, 24%, 14%... of the gap per frame). |
| Drawn puck in rollback frames | 0.01–0.02 | 0.01–0.02 (the puck barely corrects since stage 2; its larger per-frame moves, up to 0.76, are real shoves by the bot) |

- **Check 3** (other players' corrections visually settle within ~0.1 s): passes by construction and measurement (continuous correction frame, exponential 0.1 s ease). It can only be **seen** properly at full frame rate: stage 4.
- **Check 4** (visible puck jump ≤ 0.3 studs per frame from corrections): passes, max 0.02 in rollback frames.
- **Limitation:** with Studio in the background at ~15 fps, a 0.1 s ease is only 1–2 frames. The design assumes 60 fps; on slow devices the ease will look quicker.

## 12. Stage 4: your two-player test (instructions)

1. Save the place. In Studio: **Test → Clients and Servers**, Local Server, **2 players**, then Start. Two client windows open.
2. Optional: set the network simulator (Device Simulator toolbar → Network, or ask me) to ~120 ms and to ~150 ms. The current Studio setting is 55 ms each way, ±10 ms jitter, 0.5% loss.
3. Things to try and judge:
   - Skate around each other and watch the **other** player's skater and stick: smooth, or jumpy?
   - **Puck battles:** both go for a loose puck; one carries while the other pokes/sweeps; pin the puck between blades.
   - **Passes** between the two.
   - **Body bumps:** skate into each other.
   - **Your own** controls should feel exactly as before.
4. Report what looked or felt wrong, and when. If something looks off, F2/F3 and the overlay still work in each window.

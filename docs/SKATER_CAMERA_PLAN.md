# Milestone 2: Skater + first-person camera (plan agreed 2026-11-25; done 2026-11-25)

Roadmap entry (PUCK_GAMEPLAY_RESEARCH.md §8.5): momentum skating with W thrust, S slow down / skate backwards, C hard stop, A/D turn, glide and edge grip, Ctrl carve with crouch, Shift sprint and Space jump on a shared stamina bar. A camera with pitch offset, FOV and sensitivity settings, RMB free-look, and hold-LMB puck tracking. Design: §6.2 (skating) and §6.5 (camera) of that doc, plus decisions 2, 3 and 7.

## 1. What exists today

- **Skating** (`Simulation/SkaterSim`): W thrust with a tapering accel curve, S brake (eases in over 0.25 s), then backwards skating, A/D turning with an eased yaw rate, glide loss, edge grip with a speed cap. All of it was tuned in Milestone 0 playtests.
- **Inputs:** the `Sprint`, `Carve`, `Jump` and `HardStop` actions already exist and are read and cleaned up by `readInput`, but nothing uses them.
- **Camera** (`CameraController`): first person at the skater's eye, facing the heading, pitched down 18°, FOV 95. Nothing else.
- **Not built:** hard stop, carve, sprint, stamina, jump, free-look, puck tracking, bob or FOV kick, settings sliders.

## 2. Proposal

Everything new goes in the shared simulation (`SkaterSim`), like the existing skating. Client and server run the same math on the same inputs, and the server stays authoritative. Stamina is simulation state on the skater's root, so a client can't sprint or jump more than its stamina allows. The camera stays render-only on the client.

### 2.1 Skating moves (starting numbers, all in `Config.Skater`)

| Move | Key | How it works | Starting numbers |
|---|---|---|---|
| **Sprint** | Shift (hold) | More thrust and a higher top speed while held, with W, and stamina left. Drains stamina. | Top speed 25 → **32**, accel ×**1.4**. Full stamina = **4 s** of sprint. |
| **Stamina** | none | One bar, 0–1. Refills after a short pause once you stop using it. | Refill starts **1 s** after last use; empty to full in **5 s**. |
| **Hard stop** | C (hold) | Skates turn sideways: strong braking with no ramp, and sideways speed is killed too. The heading doesn't change. | **55** studs/s² (the S brake is 30 after its ramp). Full speed to stop in ~**0.45 s** / ~**6 studs**. |
| **Carve** | Ctrl (hold) | Tighter, grippier turns, and the skater crouches (camera drops). | Turn rate 150 → **230**°/s, edge grip 6 → **10**, camera **0.6** studs lower. |
| **Jump** | Space | A small hop, for quick turns and for getting in front of shots and passes (Q21). In the air the skates don't grip: A/D turn the body faster than on the ice while the skater keeps sliding the way it was going, and no thrust. On landing, edge grip swings the speed toward the new heading. The stick comes up with the body. Costs stamina; no jump below the cost. | **1.5** studs high (~0.45 m, ~0.6 s in the air). Costs **25%** stamina. Air turn rate **360**°/s (proposed; tune in the stage 2 playtest). |

- **Stamina bar:** a small, plain HUD bar, shown only when it isn't full. Styling comes later.
- **Carve key:** the research doc flagged that Ctrl combos may be caught by Studio shortcuts. If the stage 1 test shows that, the fallback is Left Alt. Keys stay in `ReplicatedStorage.Inputs`, ready for a rebinding menu later.

### 2.2 Camera (client only, `CameraController`)

- **Hold right mouse, free-look:** the mouse turns the view instead of the stick (yaw ±120°, pitch limited). The stick holds its last target. On release the view eases back to the heading in ~**0.2 s**.
- **Hold left click, puck tracking:** the view eases onto the puck in ~**0.15 s** (no instant cut) and keeps it centered while held. The mouse still drives the stick. On release the view eases back.
- **Bob and sway:** a very small up/down bob tied to skating speed and strides. FOV widens a few degrees while sprinting. Both are on by default, with a single `Config.Camera` switch to turn them off.
- **Settings sliders (FOV, sensitivity): proposed for later,** with the lobby/settings UI. The values already live in `Config`.

## 3. Stages

One system at a time; each ends with measured checks and your playtest.

1. **Stage 1, ground moves:** sprint and stamina (with the bar), hard stop, carve.
2. **Stage 2, jump:** on its own, because it's the only move that leaves the ice. It touches the skater's floor contact, the stick's height, and prediction.
3. **Stage 3, camera:** free-look, puck tracking, bob, sway and FOV kick.

## 4. Acceptance checks

**Stage 1**
1. **Sprint:** reaches 32 (±0.5); plain W still tops out at 25. Stamina runs out in 4 s (±0.1), then sprint stops; refill timing as set.
2. **Hard stop:** from 25, stops within 0.5 s and 7 studs; sideways drift is gone too.
3. **Carve:** turning circle at 20 studs/s is clearly tighter than without (measured diameters). Carving never adds speed.
4. **Agreement:** at ~120 ms ping, 0 skater corrections over 20 runs of each move. Stamina is equal on client and server.
5. **Handling still works:** the stage 3 carry checks (`RINK_PUCK_PLAN.md` §12) still pass while sprinting and carving.

**Stage 2**
6. **Jump:** height 1.5 (±0.1), time in the air as calculated, lands cleanly (no bounce, no sinking). No jump without stamina.
7. **Agreement:** 0 skater corrections over 20 jumps at ~120 ms. The stick and puck stay stable through a jump.

**Stage 3**
8. **Free-look and tracking:** easing times as set, no jitter. While tracking, the puck stays within 2° of the screen center while you skate and it moves.
9. **Stick unaffected:** free-look really freezes the stick target, and tracking doesn't change how the mouse drives the stick.

## 5. Risks and limitations

- **Jump under server authority:** leaving the ground changes the skater's contact with the ice. If Roblox's own contact causes corrections on landing, we may handle the landing ourselves, as we did for the puck. Stage 2 measures this first.
- **Hard stop and the stick:** a sudden stop throws the blade forward relative to the body. The stick is velocity-capped, so it should follow, but a carried puck may squirt forward (that's realistic). Checked in stage 1.
- **Only the local player's camera** is affected. Other players' crouch and jump are visible only through the collider for now, since the visual body rig comes later.
- **The bar is plain.** HUD styling is a later pass.

## 6. Questions (answered 2026-11-25)

- ~~Q20.~~ **Sprint as proposed:** top speed 25 → 32, a full bar = 4 s of sprint, refill starts 1 s after you stop, empty to full in 5 s.
- ~~Q21.~~ **Jump: a small 1.5-stud hop costing 25% stamina.** Its main uses are movement, turning around quickly, and blocking (hopping in front of shots and passes). Style comes second. So the plan now **allows turning in the air** (§2.1), and blocking relies on the skater's body still colliding with the puck (Roblox collision, unchanged).
- ~~Q22.~~ **Keep both.** S is the gentle brake that eases in and turns into skating backwards. C is the hard hockey stop, full speed to a stop in about 0.45 s.
- ~~Q23.~~ **Carve on Ctrl**, Left Alt as the fallback if Studio takes Ctrl combos. Turn rate 150 → 230°/s with more grip, camera crouches 0.6 studs.
- ~~Q24.~~ **Approved:** while LMB tracks the puck, the mouse still drives the stick. RMB free-look freezes the stick.
- ~~Q25.~~ **Bob and sprint view-widening on by default, subtle,** with one `Config` switch to turn them off.
- ~~Q26.~~ **Sliders wait for the settings menu;** FOV and sensitivity stay in `Config`.

## 7. Stage 1 results: sprint, stamina, hard stop, carve (2026-11-25)

**Built:**
- `Simulation/SkaterSim`:
  - **Sprint:** Shift with W, top speed 32 (30 after the playtest), thrust ×1.4. After a sprint, holding W eases back to 25 at `OverSpeedDecel` (4 studs/s²).
  - **Stamina:** attributes `Stamina` and `StaminaIdle` on the root. Sprint drains it over 4 s; refill starts 1 s after last use, 5 s empty to full.
  - **Hard stop:** C brakes all horizontal speed at 55 studs/s², no ramp. Turning still works.
  - **Carve:** Ctrl gives a 230°/s turn rate and edge grip 10.
  - The sim also sets `Sprinting` and `Carving` attributes, for the camera now and the FOV kick in stage 3.
- `Config.Skater`: `SprintMaxSpeed`, `SprintAccelScale`, `OverSpeedDecel`, `SprintDuration`, `StaminaRegenDelay`, `StaminaRegenTime`, `HardStopDecel`, `CarveTurnRate`, `CarveEdgeGrip`. `Config.Camera`: `CarveCrouch` 0.6, `CrouchTime` 0.12.
- `CameraController`: the eye eases down 0.6 studs while carving.
- `StaminaBar` (new LocalScript): a plain bar at the bottom center, shown only while stamina isn't full, reddish below 25% (a jump's cost).

**Measured live at ~121 ms ping.** Times are from when the move actually started on the server: input takes ~0.23 s to make the round trip in these scripted tests.

| Check | Result |
|---|---|
| 1. Sprint | ✅ Plain W tops out at 24.8. Sprint tops out at 31.7 and stamina empties ~4.0 s after the sprint starts. Holding W+Shift with no stamina, the speed eases from 31.7 to 29.7 in 0.5 s. Refill from 5% to full in 4.7 s, starting about 1 s after the sprint ends. |
| 2. Hard stop | ✅ From 24.7: **0.43 s, 5.0 studs**. From 30.3 (sprint): 0.55 s, 7.6 studs. Sideways drift going in (−1.75 studs/s mid-turn) is gone: 0.000 after. |
| 3. Carve | ✅ Turning circle at ~20 studs/s: gliding **9.6 studs (carve) vs 13.9 (normal)**; holding W 12.7 vs 19.5. The velocity turns at 230°/s vs 138–150°/s. Carving keeps speed a little better while gliding (19.2 vs 16.8 steady) and never goes above what plain turning reaches. |
| 4. Agreement | ✅ **0 skater, stick or puck corrections** over the full run of sprints, stamina drain and refill, hard stops and carve circles. The only corrections were the tests' own teleports. |
| 5. Handling | ✅ Catch-up at full sprint (31.5) and closing 3/6/10: the puck leaves at most 0.66 studs/s faster than the skater, opens a gap of up to 0.05 studs, and is back on the blade after 0.17 s. Same as at 25 (§12 of RINK_PUCK_PLAN). 0 puck corrections apart from placements. |

**Findings:**
- **A skater pressed against a goal gets many corrections** (skater, blade, shaft). Found by accident: the first test run started the skater inside the east goal. Body-vs-part contact is Roblox's own collision, like the boards. Worth a look with checking (Phase 5).
- Turning while holding W reaches ~26.3 studs/s, a little over the 25 top speed, because the sideways part of the velocity adds to the forward part. This was already there before stage 1 and is unchanged.
- Ctrl combos and Studio shortcuts (Q23) can only be checked with real keys: **check in your playtest that Ctrl+W/A/D carve without triggering Studio**.

**Playtest (2026-11-25):** "feels good". Ctrl carve works with no Studio shortcut conflict. Sprint top speed lowered **32 → 30** ("decrease top speed a little"). Plain skating stays 25.

## 8. Stage 2 results: jump (2026-11-25)

**Built** (`Simulation/SkaterSim`, `Config.Skater`):
- **Jump (Space):**
  - Triggers on the press only (holding doesn't repeat; attribute `JumpHeld`), from the ice, with at least 25% stamina, which it costs.
  - Take-off speed √(2·g·1.5) ≈ 9.9 studs/s.
- **On the ice:** the body's bottom is within `GroundTolerance` (0.15) of the ice and it isn't rising faster than `GroundMaxRiseSpeed` (2). The sim sets the attribute `Airborne` (for the camera later).
- **In the air:** no thrust, braking, hard stop, sprint, carve or edge grip; the skater keeps sliding as it was. A/D turn at up to `AirTurnRate` 360°/s, building at `AirTurnAccel` 2000°/s², so a hop turns about 180°. On landing, normal skating resumes.
- **The yaw spin is now set directly each step** (`AssemblyAngularVelocity.Y` = the turn rate), as the velocity already was. The `Upright` constraint only keeps the body level. Without this, 2–3 of 8 hop-turns gave spin-speed corrections mid-air.
- The stick needed no change: the blade's height already follows the body, so it lifts with the jump.

**Measured live at ~122 ms ping:**

| Check | Result |
|---|---|
| 6. Jump | ✅ Height **1.48–1.49** (target 1.5 ± 0.1). Time in the air 0.58 s moving and 0.70 s standing as measured; 0.61 s by calculation, and the frame-based landing detection explains the spread. Landing: no bounce standing, a 0.06-stud settle at 20 studs/s, no sinking (resting height after landing within 0.003). Holding Space for 2.5 s: **1** jump. At 10% stamina: **no** jump. |
| 7. Agreement | ✅ After the spin fix: **0 corrections** over 20 jumps (12 hop-turns at 20 studs/s, 4 standing, 4 moving) and the ice turning circles. Hop-turns rotate **183°** in the air every time. Ice turning is unchanged (circles 19.5 and 12.6 studs). A puck resting on the blade is untouched by a standing jump (moved 0.00 studs in 3 of 3). |

**Findings:**
- **After a 180° hop-turn you slide backwards at the speed you had** (velocity ~174° off your new heading), since the skates bite along the same line. Pressing W then brakes (30 studs/s²) and skates you forward. That's how a real pivot works, but **check whether it feels right in the playtest**: we could also bleed some speed on landing.
- Speed is kept through the air: a 20 studs/s jump lands at about 20.

**Playtest (2026-11-25):** "feels good". Kept as is, including the backwards slide after a hop-turn.

## 9. Stage 3 results: camera (2026-11-25)

**Built:**
- `CameraController`:
  - **Hold right mouse, free-look:** the mouse turns the view, up to ±120° of yaw, pitch −75°..+45°, at `LookSensitivity` 0.004 rad/pixel. On release it eases back in `LookReturnTime` 0.2 s.
  - **Hold left click, puck tracking:** the view eases onto the puck in `TrackInTime` 0.15 s and follows it; on release it eases back in `TrackOutTime` 0.2 s.
  - **Effects** (`Config.Camera.Effects`, on): while pushing with W on the ice, the eye dips up to `BobHeight` 0.05 studs each stride and rolls up to `SwayRoll` 0.5°, scaled by speed, with one stride cycle per `StrideLength` 20 studs. While sprinting, the FOV widens by `SprintFovKick` 4°.
- `StickInputController`: while right mouse is held, mouse movement doesn't reach the stick, so it keeps its last aim. Left click doesn't affect the stick (Q24).
- `DebugOverlay`: the key help lists all the new controls.

**Measured live.** Studio rendered at ~15 fps in the background during these runs, so times are good to about one frame (0.067 s). Real mouse buttons were pressed through the MCP mouse tool.

| Check | Result |
|---|---|
| 8. Free-look and tracking | ✅ **Tracking:** with the puck ~50° off to the side, the view is within 2° of it after 0.13 s and 95% of the way after ~0.2 s. While held, with the skater moving and the puck sliding across, the puck stays within **0.3°** of the screen center (one 3.8° frame when the test teleported the puck). Release: back to the default view in 0.20 s. **Free-look: not measured.** The MCP mouse tool moves the cursor but produces no in-game mouse movement (the stick didn't move either), so the free-look turn needs your playtest. |
| 9. Stick unaffected | ⚠️ Partly. Holding left click didn't change the stick's aim. Free-look freezing the stick also needs real mouse movement, so it's for your playtest. |
| Effects | ✅ FOV 95 → **99** while sprinting, back to 95 after. Eye dip up to 0.03 (at ~20) and **0.05** (sprinting), roll ±0.3° and **±0.5°**; both 0 while gliding. |

**Playtest (2026-11-25):**
- **Stride bob and roll turned off;** the sprint view-widening stays. `Config.Camera.Effects` is split into `StrideBob` (false) and `SprintFov` (true).

- **Free-look confirmed working.**

**Also from this playtest (goals, RINK_PUCK_PLAN §11):** the puck came off the posts too fast. `Config.Goal.FrameRestitution` went 0.6 → 0.45, which was still "too far, especially on harder shots." So the post and crossbar bounce now **depends on how hard the puck hits**:
- 0.45 up to 20 studs/s into the post (`FrameHardSpeedStart`);
- easing to **0.30** at 80 and up (`FrameRestitutionHard`, `FrameHardSpeedFull`).

It's livelier than the boards (0.2) at every speed. Code: `PuckGoal`, per-piece `restitutionHard`. Playtested: "feels good." Edit-mode math run, straight-on hits:

| Into the post | Back off the post | Back off the boards |
|---|---|---|
| 15 | 6.8 (45%) | 3.0 |
| 30 | 12.8 (42%) | 6.0 |
| 60 | 21.0 (35%) | 12.0 |
| 80 | 24.0 (30%) | 16.0 |
| 100 | 30.0 (30%) | 20.0 |


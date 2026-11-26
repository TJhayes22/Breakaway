# Milestone 2: Skater + first-person camera (plan agreed 2026-11-25)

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

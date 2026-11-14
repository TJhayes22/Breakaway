# Stick Design

_Living design doc for the hockey stick. Last updated 2026-11-13 (Milestone 0b part 1 complete, §10; part 2 contact model proposed, §11; full-tilt pose rework proposed, §12)._

This doc records what we've **decided** about the stick and what's still **open**, so changes start from an agreed plan instead of trial and error. Rule going forward: anything that changes what's physical, what collides, or how a system works gets written here and agreed **before** code changes. Feel tuning (numbers) can happen directly.

---

## 1. Goals

1. The stick feels like Puck: the blade goes where the mouse says, the forehand and backhand flip naturally through the middle, and shots come from real stick motion.
2. The stick is a **physical object**: the blade **and shaft** collide with the puck (and later with other sticks), never with skaters.
3. The stick always looks **connected to the player**, at every reach, including max reach ([reference](../reference_images/max_reach_blade_on_ice.png)).
4. It works under Server Authority: client and server compute the same stick each 60 Hz step, so there's no misprediction.

---

## 2. Settled decisions

| Topic | Decision | Where |
|---|---|---|
| Handedness | **Right shot.** Forehand is the right side. Arc is **58° both ways** (left was 48°; widened 2026-11-09: "move the whole stick more to the left like the forehand side"). | `Config.Stick.Handedness`, `ArcRight/ArcLeft` |
| Blade yaw model | From the Puck video. The toe always points away from the middle. **Right of middle:** forehand faces forward. **Left of middle:** backhand faces forward. Crossing the middle, the blade **rotates smoothly** through toe-forward. | `StickSim.computeBladeYaw` |
| Face angle at the sides | Forward face turns **inward** (toward center), up to **30°** at full side reach. | `BLADE_YAW.SideMax` |
| Flip width | The flip happens across lateral −0.15 … +0.15. | `BLADE_YAW.FlipWidth` |
| Pulled back | The blade squares up (face straight ahead), based on depth only, on both sides. | `BLADE_YAW.PullBackFull/Start` |
| Closest blade distance | **2.3 studs** in front of the body (was 3.3). Fully pulled back, the blade sits at the bottom edge of the screen. | `MinBladeForward`, `ReachMin` |
| Stick sensitivity | **0.0018** aim units per pixel (was 0.0028). | `Config.Input` |
| Scroll tilt | A wrist roll: a fixed roll of the blade around its long axis, in 12.5° steps, ±4 steps, that stays with the blade as it swings across (§10.8, Q6). **Scroll down opens the forehand** (lifts the puck) and closes the backhand; **scroll up closes the forehand** and opens the backhand. | `StickSim` (`alpha` in `computeTarget`) |
| Lift | Past `LiftStart` the stick swings up around the hands like a baseball bat, toe first, up to 55°. | `LiftPitchMax` |
| Shaft is physical | The shaft collides with the puck and other sticks, never with skaters, ice or boards. (A visual-only shaft was tried and **rejected**, 2026-11-09.) | collision group `Shafts` |
| Drive method | The stick is moved by setting its velocities in the simulation, not by constraints. Constraints mispredicted in Milestone 0. | `Config.Stick.DriveMode = "Velocity"` |
| Debug | **F2** shows lateral/depth, active face (FOREHAND/BACKHAND/flipping), and the toe target vs. the measured toe. | `DebugOverlay` |

---

## 3. How the stick works today

- **One physical assembly:** the blade (the root part) plus a 5-stud shaft **welded** to it at a fixed 40° lie angle.
- **Each step, `StickSim.computeTarget` turns the aim into a target pose for the blade:**
  - **Position:** the arc angle from lateral, the reach from depth.
  - **Orientation:** the yaw model plus the scroll tilt.
  - **Lift:** applied on top.
- `driveByVelocity` then sets the assembly's velocities to pull the blade toward that pose.
- The shaft just comes along, fixed in the blade's frame.

**The problem:** the shaft's angle and length are fixed relative to the blade, so its top lands wherever the blade puts it. At max reach the top is about **2.7 studs in front of the player**, so the stick looks like it's floating. In Puck, the shaft always runs back to the player's hands.

---

## 4. Plan: option B, the stick is posed from two points

The blade target (from the mouse) and the **hands** (a point fixed to the body) together decide where the stick is. The shaft always runs from the blade's heel back to the hands, at any reach and while lifting. This is how Puck's stick works (it has a separate controller pulling the handle toward the hands; see the research doc §3.4).

### 4.1 Hands point (decided Q3: hands move opposite the blade)

- **Base position:** `HandAnchor`, relative to the body center. Starting value **(−0.6, 0.5, −1.1)**: left of center, at chest height, a little forward.
  - With the blade straight ahead at max reach, that puts the butt end at the bottom edge of the screen, matching the reference screenshot. The value was measured on screen during the reverted experiment.
  - Mirrored for a left shot.
- **Movement:** like the Puck video, the hands drift opposite the blade, sideways only:

  `hands.x = HandAnchor.x − HandSwing × bladeTarget.x`, with the shift clamped to ±`HandSwingMax`

  - `bladeTarget.x` is the blade target's sideways offset from the body center, in studs.
  - Starting values: `HandSwing = 0.15` and `HandSwingMax = 1.0`. With the blade far right (~5.5 studs), the hands move ~0.8 studs left. With the blade far left (~4.8), they move ~0.7 right.
- **Computed from the blade's target, not its actual position,** so client and server always agree. The same point is used for the shaft and as the lift pivot.
- **Tuning:** raise `HandSwing` for a stronger cross-body swing; set it to 0 for fixed hands.

### 4.2 The geometry catch (decided Q1: **B2**)

A real stick is rigid: the blade meets the shaft at a fixed angle (the lie). If the shaft has to point at the hands, its slope changes with reach: shallow at max reach (~30°) and steep pulled back (~65°). A rigid stick can't do all three of these at every reach:

- (a) keep the blade flat on the ice
- (b) keep the blade's direction exactly as the current yaw model says
- (c) have the shaft point at the hands

Two ways to resolve it:

**B1: one rigid stick (closest to real physics)**
- Blade and shaft are one welded piece. To keep the shaft on the hands and the blade on the ice, the stick rolls around its shaft.
- **Consequence:** the blade's face angle and direction become partly a result of reach. The face opens or closes and the toe swings as you reach in and out, on top of the yaw model.
- That changes the blade behavior you just approved, and fighting that coupling is likely to put us back in the tuning loop.

**B2: two physical pieces, each placed exactly (chosen 2026-11-09)**
- **Blade:** behaves exactly as it does now. Same yaw model, tilt and lift, same target.
- **Shaft:** its own physical part. Each step it's driven to lie along the line from the blade's **actual** heel to the hands. Same velocity drive and Server Authority setup as the blade.
- **Collisions:** both pieces hit the puck; neither hits skaters. A `NoCollisionConstraint` stops a player's own blade and shaft from colliding with each other.
- **Joint:** they're not welded, so a gap can open at the heel during very fast moves. It's limited by how closely the shaft tracks its target, and we measure it in the acceptance checks.
- **What it keeps:** the approved blade feel and a physical shaft, and it fixes the floating.

### 4.3 Shaft length (decided Q2: **long**)

A physical part's length should stay fixed: resizing a simulated part every step is risky for prediction. But the distance from heel to hands changes a lot with reach, from ~3.3 studs pulled back to ~6.6 at max reach. So:

- **Long shaft (~6.6 + a little):**
  - Always reaches the hands.
  - Pulled back, the extra length sticks out past the hands, upward past the camera.
  - Puck does something similar: pulled back in the middle, only the butt end shows at the bottom of the screen.
- **Medium shaft:** shorter overhang when pulled back, but the top falls short of the hands at max reach. That's a smaller version of the floating problem.
- **Chosen: long shaft.**
  - Length = the heel-to-hands distance at max reach, plus a butt overhang of ~0.5. That's about 7 studs; the exact value gets measured during implementation.
  - The shaft starts at the heel and runs toward the hands, so it always reaches them.
  - We check the pulled-back view. If the overhang crosses the camera badly, the fallback is to hide the part of the shaft above the hands on the local player's screen only (a visual trick, no physics change). That fallback gets agreed with you before it's built.

### 4.4 Lift

The blade swings up around the hands, toe first. The shaft follows automatically, because it always runs from the heel to the hands.

### 4.5 Collision groups

| Piece | Puck | Other players' sticks (later: tie-ups) | Skaters | Ice / boards |
|---|---|---|---|---|
| Blade (`Sticks`) | yes | yes | no | yes |
| Shaft (`Shafts`) | yes | yes | no | no (it wedged the stick in Milestone 0) |

Own blade and own shaft never collide with each other (`NoCollisionConstraint`).

### 4.6 Weight

- Today the stick weighs ~7× the puck (blade + shaft together).
- With B2, each piece is driven separately. The blade is ~2.4× the puck at the current density, so raise its density to keep it ~7×. The shaft gets a similar weight.
- Weight only matters during a single step, since the drive resets velocities every step. It mostly decides how much the puck can shove the stick during contact.

---

## 5. Acceptance checks (all must pass before the playtest)

Measured over MCP, with your hands off Studio:

1. **Blade unchanged:** at the 10 standard positions (far L/R, mid L/R, center, pulled back L/R/center, mid-flip, lift), the blade's target pose is identical to the committed part 1 (`1a8910a`).
2. **Shaft on the hands:** the shaft's line passes within **0.1 studs** of the hands point at every standard position, at rest. The hands shift opposite the blade (far right → hands ~0.8 left; far left → ~0.7 right; center → base position).
3. **Joint:** heel-to-shaft gap **< 0.1 studs** at rest; worst case reported during a fast flick.
4. **Max reach looks like the reference:** the butt end is at the bottom edge of the screen, left of center (screen-position check like the reverted experiment).
5. **Puck hits the shaft:** a puck slid into the shaft bounces off it.
6. **No collisions with skaters:** pushing the blade and shaft into your own body doesn't move it.
7. **No misprediction:** 0 or near-0 stick mispredictions during sweep and flip tests at 0 and 110 ms ping (Milestone 0 method).
8. **Shots unchanged:** forehand and backhand flick tests give the same direction (±30° inward) and similar speeds as part 1.

Then **one** feel playtest by you.

---

## 6. Implementation steps

1. `Config`: `HandAnchor`, `HandSwing`, `HandSwingMax`, the shaft length and thickness, the blade and shaft densities.
2. `PlayerSetup`: build the shaft as its own unwelded part, plus the `NoCollisionConstraint`.
3. `StickSim`:
   - `handAnchor(root, heading, bladeTarget)` (§4.1).
   - Lift pivots on the hands.
   - Shaft target computed from the blade's actual heel to the hands.
   - Drive the shaft by velocity, the same way as the blade.
4. `Simulation`: register the shaft as its own predicted assembly.
5. Run the acceptance checks, export to `/scripts`, commit, then your playtest.

---

## 7. Open questions

- ~~Q1.~~ **Decided 2026-11-09: B2** (two pieces, blade unchanged).
- ~~Q2.~~ **Decided 2026-11-09: long shaft**, always reaching the hands.
- ~~Q3.~~ **Decided 2026-11-09: hands move opposite the blade** (§4.1).
- ~~Q5.~~ **Decided 2026-11-09: (a) toe follows the hands line when extended, with a blend knob, plus a telescoping two-piece shaft** (§10).
- ~~Q4.~~ **Decided 2026-11-09: scroll down lifts the puck** on the forehand (opens the forward face). Since Q6, the same roll lifts on the backhand with scroll up.
- ~~Q6.~~ **Decided 2026-11-09: scroll tilt is a wrist roll** that stays with the blade, so a closed forehand becomes an open backhand (§10.8).

## 9. B2 implementation results (2026-11-09)

### 9.1 What was built and measured

- **Built:**
  - The shaft is its own physical part.
  - Each step it starts at the blade's heel, using where the blade **will be** at the end of the step, so it doesn't trail.
  - It stays in the vertical plane through the blade's long axis, so it's always in line with the blade. Scroll tilt doesn't move it.
  - Within that plane it angles as close to the hands as it can.
  - It's placed exactly each step (it closes the whole error every step).
  - Shaft length is 7.8.
  - The hands swing opposite the blade.
- **Results:**

| Check | Result |
|---|---|
| 1. Blade unchanged | ✅ Same positions and yaw as the checkpoint formula (0 error). Lift is different **by design**: it now pivots on the swinging hands (§4.4). |
| 2. Shaft on the hands | ⚠ Within 0.2–0.6 at center, max reach center and far left. 1.1–1.4 at far right, max right, pulled back right and full lift. **~2.9 at mid reach to the sides (aim.X ±0.5) and mid-flip** (see 9.2). |
| 3. Heel joint | ✅ 0.006–0.031 studs at rest. Worst 0.166 during a 66 studs/s flick. |
| 4. Max-reach look | ✅ Max reach center: the shaft runs off the bottom of the screen at center. Max right: off the bottom at 76% across. ⚠ Pulled back in the middle: the shaft stands nearly vertical in front of the camera (leaves the top of the screen). |
| 5. Puck hits the shaft | ✅ A puck thrown at the shaft stops on it; the control throw passes. |
| 6. No skater collisions | ✅ Collision groups verified. Own blade and shaft ignore each other (NoCollisionConstraint). |
| 7. Misprediction | ✅ 0 events in 6 s of sweeps, flips and lift at 0 ms and with 110 ms incoming lag. (Caveat: the lag was set via Studio's network setting and wasn't independently confirmed.) |
| 8. Shots unchanged | ✅ Forehand 20.3 studs/s at −29.8° (was 19.4 at −27.6°). Backhand 15.7 at +29.3° (was 16.1 at +29.4°). |

### 9.2 The remaining conflict (Q5)

- **The rule:** a shaft that's in line with the blade can only reach the hands if the toe points roughly away from the hands.
- **Where it breaks:** our blade-yaw model turns the toe almost straight sideways (~79°) at mid reach, so the face looks forward. In those spots the in-line shaft lies across in front of the player instead of coming back to the hands. Puck looks like this only when **pulled back** (video 19.5 s). At mid reach, Puck's toe follows the hands-to-blade line (~45° at mid-right, video 8–9 s).
- **Options:**
  - **(a) Toe follows the hands-to-blade line when extended** (Puck geometry). The blade squares up only when pulled back.
    - The stick always looks connected.
    - The face is no longer near-square at mid reach, so it changes the approved blade feel.
    - Could be a blend knob (0 = today's yaw, 1 = Puck line) to compare in one playtest.
  - **(b) Allow a small bend at the heel:** the shaft turns partly toward the hands, by up to N°. It's more connected but shows a kink, which you disliked in the earlier experiment.
  - **(c) Keep it:** the stick lies across in front at mid reach.
- **Separate issue, pulled back in the middle:** the shaft stands nearly vertical in front of the camera. Possible fixes:
  - cap the shaft's angle above the ice
  - hide the part above the hands on your own screen only (the fallback in §4.3)
  - let the blade go under the camera, like Puck

## 10. Q5 fix: toe follows the hands, telescoping shaft (decided 2026-11-09)

### 10.1 Your playtest feedback on B2

- "The stick is a little too long."
- "When it's far away it still looks really disconnected from the player."

### 10.2 What we measured (B2, shaft 7.8)

| Position | Shaft misses hands by | Shaft past the hands |
|---|---|---|
| Center, max reach | 0.6 | 2.0 |
| Center, pulled back | 0.6 | **4.6** (above your head) |
| Far right, max reach | 1.4 | 0.5 |
| Mid-right, max reach | **3.7** | 2.3 |
| Mid-left, max reach | **4.3** | 3.6 |

- **Disconnect:** the yaw model points the toe ~79° sideways at diagonals, but the hands line is only ~40° off forward.
- **Too long:** one fixed-length shaft has to be long enough for max reach, so closer in it sticks out past the hands.

### 10.3 Fix 1: toe follows the hands line when extended (option a)

- **Line yaw:** the direction from the hands to the blade target, flat on the ice. It's computed from the aim only (hands and blade target are both pure functions of aim), so client and server agree.
- **The blend:** `toeYaw = modelYaw + HandsLineBlend × (1 − pullBack) × (lineYaw − modelYaw)`
  - `modelYaw` is today's approved yaw (§2).
  - At `HandsLineBlend = 1` and extended, the toe sits exactly on the hands line, so the in-line shaft reaches the hands.
  - Pulled back, the toe still squares up as today. There the shaft can miss by about 1 stud, like Puck's pulled-back look.
  - **`HandsLineBlend`** (Config, 0..1, starts at **1**): set it to 0 for the old yaw, to compare.
- **Consequences, to judge in the playtest:**
  - At extended diagonals the forward face turns ~50° inward (was ~11°), so shots from there go more across the body.
  - **The forehand/backhand flip gets more gradual when extended.** The hands line only crosses straight-ahead slowly as the blade moves across. Around center the toe points mostly forward and the face looks sideways over a wider range than the snappy ±0.15 flip. Pulled back, the flip is unchanged.
  - This is the geometric price of an in-line shaft that reaches the hands. A lower blend trades connection back for the snappier flip.
- **Scroll tilt:** at first this still used the lateral-based `flip` value for its sign. With the gradual toe, that made the blade snap-roll in the middle; fixed in §10.7.

### 10.4 Fix 2: telescoping shaft

- **Two physical pieces** on the same line, from the heel toward the hands:
  - **Lower shaft:** starts at the heel and runs up. Fixed length `ShaftLength`.
  - **Grip:** its butt end sits `ButtOverhang` past the hands and it runs down toward the heel. Fixed length `GripLength`. Slightly thicker and darker, like taped grip; it overlaps the lower shaft.
- **Lengths:** the heel-to-hands distance ranges from ~3.3 (pulled back) to ~7.5 (max reach right).
  - The grip must not reach past the heel, so `GripLength ≤ shortest distance + ButtOverhang`.
  - Together the pieces must span the longest distance: `ShaftLength + GripLength ≥ longest + ButtOverhang`.
  - So pulled back, the lower shaft pokes ~0.5 past the grip's butt. Two pieces can't hide that completely (the range is more than 2×). Total past the hands is ~1 stud at worst, vs. 4.6 today.
  - Exact values are measured during implementation.
- **Both pieces** are their own predicted parts, driven deadbeat like today's shaft.
  - Collision group `Shafts`: they hit the puck and other sticks, never skaters, ice or boards.
  - `NoCollisionConstraint` between all three own pieces (blade, shaft, grip).
- **If the shaft line misses the hands** (pulled back), the grip sits at the point on the line nearest the hands, so the stick stays one straight piece.

### 10.5 Acceptance checks

1. The blade position is unchanged. The yaw is unchanged at `HandsLineBlend = 0`.
2. Extended (depth ≥ 0.5) at every standard position: the shaft line passes within **0.15** of the hands.
3. Past the hands: **≤ ~1 stud** at every standard position, including lift.
4. The grip never extends past the heel. Grip and lower shaft overlap at every position (no gap in the stick).
5. Misprediction: 0 or near-0 in sweep, flip and lift tests (same method as §9).
6. Flick test: report forehand and backhand shot directions and speeds (expected to change at diagonals; not a pass/fail).
7. Then your feel playtest, including a comparison at `HandsLineBlend = 0.5` and 0.

### 10.6 Results (2026-11-09; ShaftLength 4.4, GripLength 3.5, ButtOverhang 0.4, blend 1)

The upper shaft piece is a part named `Handle`, because the blade already has an attachment named `Grip`.

| Check | Result |
|---|---|
| 1. Blade position | ✅ Unchanged (`bladeLocalXZ` untouched). The yaw at blend 0 is the old formula exactly (the blend term is 0). |
| 2. Shaft on the hands, extended | ✅ **0.000** miss on the whole aim grid (41×21 points) wherever depth ≥ 0.5, including lift. |
| 3. Past the hands | ✅ Extended: **0.4** everywhere. Pulled back at center: 1.2. ⚠ Pulled back on the **backhand side** (lateral −0.7 … −0.15, depth < ~0.2): ~2–3 (see below). |
| 4. Grip vs heel, overlap | ✅ The handle never passes the heel (minimum 0.00). The pieces always overlap (min 0.04 static; dynamic: always overlapping, ≥ 0.58). Handle stays on the shaft line (≤ 0.07). |
| 5. Misprediction | ✅ 0 events (`RunService.Misprediction`) in 7 s of sweeps, flips, lift and a full-width flick, at 0 ms. Not re-run at 110 ms. |
| Heel gap (dynamic) | ⚠ Worst **0.27** for a frame or two, only when the blade hits its 25 rad/s turn cap during a fast pulled-back flip near center (B2: 0.17). Otherwise < 0.12. |
| 6. Flicks | Forehand from mid-right (aim 0.5, 0.6): 29.7 studs/s at **−46°**. Backhand from mid-left (−0.5, 0.6): 26.7 studs/s at **+67°**. Shots follow the new face angles, so the backhand from mid-left goes nearly sideways. |

Collision setup verified: blade, shaft and handle all hit the puck and ignore skaters; 3 `NoCollisionConstraint`s keep the player's own pieces apart. Fast sweeps (~46 studs/s) still tunnel through the puck; that's a known part-2 issue.

**Remaining pulled-back backhand case:**
- Pulled back, the blade is square (toe straight left on the backhand), so the hands sit almost directly behind the heel.
- The in-plane shaft can't point at them, so it falls back to the 40° default lie and crosses in front of you to the right.
- B2 had the same pose with a 7.8 shaft. Now it's 4.4.
- Possible follow-ups, to decide after the playtest:
  - let the hands-line blend act partly even when pulled back
  - pick a better fallback direction

### 10.7 Final tweaks from the playtest (2026-11-09)

The user's verdict: "HUGE IMPROVEMENT, this is feeling really close to puck!" Two tweaks, then this stage is complete.

1. **Backhand reach:** `ArcLeft` goes from 48° to **58°**, matching the forehand.
2. **Tilt bug:** "when our blade is tilted a lot, moving to backhand auto tilts it, but the tilt should remain the same."
   - **Cause:** the tilt's sign switched faces across lateral ±0.15. That matched the old yaw, which spun the blade 180° in the same band. With the toe following the hands, the blade only turns ~15–20° in that band, so the blade visibly snap-rolled from leaning one way to the other.
   - **Decision (the user):** the forward face keeps the same tilt on both sides. The switch happens smoothly as the blade turns, not as a snap.
   - **Fix:** the tilt's face switch follows whatever drives the yaw, using the same blend weight as §10.3.
     - **Extended:** it follows the blade's actual toe. It eases from full forehand tilt to full backhand tilt while the toe is within `TiltFlipWidth` (**±40°**) of straight ahead.
     - **Pulled back:** it uses the old lateral switch, which matches the blade's fast 180° spin there.
     - Both faces get the full tilt everywhere outside the middle (forward face pitch −50° at 4 steps, at lateral ±0.5 and ±1, at every depth).
   - **Measured:** the most the blade turns per 0.02 of lateral, at full tilt:

| Depth (aim.Y) | Old tilt switch | New | Yaw alone, no tilt |
|---|---|---|---|
| 0.8 (max reach) | 10.1° | **3.4°** | 1.6° |
| 0.45 | ~10° | **3.7°** | 1.8° |
| 0.3 | 11.9° | 13.1° | 6.5° |
| 0.2 | ~20° | 19.8° | 14.7° |
| 0.05 (pulled back) | 20.4° | 20.4° | 17.9° |

   - A ±25° window was tried first. It made the pulled-back flip much worse (48° in one step), because the roll got squeezed into a small part of the spin.
3. **Checks after both tweaks:**
   - Far left at max reach, the blade sits 23% across the screen, mirroring 77% on the right; fully on screen at every depth.
   - Extended shaft-to-hands miss is still 0.000 across the aim grid with the blade tilted 4 steps. It sticks out ≤ 0.4 past the hands, and the pieces always overlap.
   - 0 mispredictions in 6 s of tilted sweeps and flips.

**Part 1 (stick orientation, shaft, hands) is complete.** Known leftovers carried forward:
- Pulled back on the backhand side, the shaft falls back to the default lie and crosses in front of you.
- The heel gap blips to ~0.27 during fast pulled-back flips.
- Misprediction hasn't been re-run at 110 ms.
- Q4 (which scroll direction lifts) was still open at this point (since settled, see §7).

### 10.8 Q6: scroll tilt is a wrist roll (decided 2026-11-09)

**The user:** "blade tilt is good on the forehand side but should stay tilted that way, for example: say i scroll up to close tilt (deloft) and when i slide it over to backhand it should be open so the blade would lift the puck."

- **What §10.7 did:** it re-applied the tilt to whichever face pointed forward. The forward face had the same tilt on both sides, so the blade rolled over (smoothly) as it crossed the middle.
- **Decision:** the scroll tilt is a fixed roll of the blade around its long axis, like rolling your wrists in real hockey. It stays with the blade as it swings across. The blade turns around between forehand and backhand, so the same roll closes one side and opens the other:

| Scroll | Forehand | Backhand |
|---|---|---|
| Up (bladeSteps +) | closed (deloft) | open (lifts) |
| Down (bladeSteps −) | open (lifts) | closed |

- **Code:** `alpha = -tilt` (no per-side sign). `TiltFlipWidth`, `tiltSign` and the face-switch blend from §10.7 were removed.
- **Measured (target math, fresh module):**
  - At ±4 steps, the forward face's normal is ±0.77 up (50°) at every lateral and depth, with the sign switching exactly where the blade turns around.
  - The roll stays 50° relative to the blade everywhere (0.00° deviation).
  - The largest blade turn per 0.02 of lateral is 17.9°. That's the pulled-back yaw spin alone; the tilt adds nothing.
- **Q4 still stands** (scroll down lifts), but now only on the forehand. On the backhand, scroll up lifts.
- **Playtest (the user):** "awesome feels great."
- **Follow-up, the shaft rolls too:** the user noticed the two shaft pieces didn't turn with the blade's tilt.
  - Both pieces now roll around their own long axis to line up with the blade's face. Their up vector is the blade's face normal, projected square to the shaft line.
  - Position and direction are unchanged: a 0.00000 difference across the aim grid at every tilt. Untilted, the pose is the same as before (≤ 0.03°).
  - The cross-section is square, so collisions are effectively unchanged.
  - At ±4 steps the shaft rolls 42–45°, a bit less than the blade's 50°, because the shaft leans at the lie angle instead of lining up with the blade's long axis.

## 8. Not in this step

- Blade-puck contact model (Milestone 0b part 2): carry, flick, soft touches, lift assist, tunneling. **Now planned in §11.**
- Stick-on-stick tie-ups (Milestone 5).
- Visible arms and gloves (viewmodel).

---

## 11. Part 2 plan: the stick–puck contact model (2026-11-12)

**Status: stage A built, measured and playtested (§11.11, §12.9). Stage B (carry) built and measured 2026-11-14 with `FaceGrip` = 0 (§11.13); committed. Stage C (lift) built and measured 2026-11-14 (§11.14); the playtest for B and C is not done yet. Still open from stage A: the hop when the puck is pinned on the boards, and the measured 20-shot lagged series.**

### 11.1 The problem

Today Roblox's collision solver handles the stick hitting the puck. Two measured problems:

1. **Tunneling.** The blade moves up to 1.17 studs per step (70 studs/s at 60 Hz). Blade and puck together are only 0.62 studs deep, so above ~37 studs/s the blade can step right over the puck. We measured misses from ~46 studs/s (§10.6).
2. **Client and server disagree.** The same scripted swing gave different shots on each side, by up to 35 studs/s, and sometimes in a different direction (`MILESTONE_0_SPIKE.md` finding 4). The player sees the puck snap after a shot.

On top of that, we have no control over feel: carry, soft touches and lift are whatever the solver happens to do.

### 11.2 Proposal: we compute stick–puck contact ourselves

- **What changes:** Roblox no longer collides the puck with sticks. Each 60 Hz step, our own code in the shared simulation finds where the stick touches the puck and sets the puck's new velocity.
- **What stays physical:**
  - The puck still hits the blade, the shaft and the handle, and bounces off them. A fast blade can't pass through it, and nothing is visual-only. The only change is who does the math.
  - Roblox still handles the puck against the ice, boards, skaters and (later) nets, and the stick against the boards and other sticks.
  - The stick still moves exactly as it does now. Nothing from part 1 changes.
- **Why:**
  - Client and server run the same math on the same state, so they agree. This was the condition for building on Server Authority at all.
  - We can test the blade's whole path during the step, not just where it ends up, so speed stops mattering for tunneling.
  - Every part of the feel becomes a number we can tune.
  - Puck (the game) hit the same wall and added its own solver for the puck's exit.

**Options considered:**

| Option | Tunneling | Client/server agreement | Control over feel |
|---|---|---|---|
| A. Keep Roblox collisions, tune sizes | Still happens at speed | No (measured) | Little |
| B. Keep Roblox collisions, add a sweep check and correct the result after | Fixed | Poor: the solver's result still differs per side, and we'd be fighting it | Some |
| **C. Our own contact model (recommended)** | Fixed | Yes, by construction | Full |

### 11.3 How it works

**Shapes** (seen from above):
- Each stick piece (blade, shaft, handle) is a straight line with a thickness. The puck is a circle.
- A piece only counts where it overlaps the puck's height. A lifted blade passes over a puck on the ice, and a sloped shaft only touches the puck near the heel.

**Finding contact:**
- The step already knows where each piece starts and how it moves (the velocities `StickSim` just wrote).
- We split the step into 4 sub-steps and test the piece's swept path against the puck's path in each. Contact is found at any blade speed.
- It's pure math with no physics queries: about 6 players × 3 pieces × 4 sub-steps of a few dozen arithmetic operations.

**Response,** at the moment of contact:
- **Normal direction:** the direction the surface faces at the contact point.
  - On a flat face, that's the blade's real 3D face direction, including scroll tilt and lift.
  - At the toe or heel, it points straight out from the end.
- **Bounce:** the puck takes the blade's speed along the normal, plus a little bounce (`Restitution`, starting at 0.2).
  - A blade moving at 40 studs/s into a resting puck sends it off at ~48.
  - The blade's speed at the contact point includes its rotation, so the toe hits harder during a fast turn.
- **Friction along the face** (`FaceFriction`): the harder the hit, the more the puck is dragged in the direction the blade is moving, not just where the face points.
- **The blade is not slowed by the puck.** The stick's velocity is rewritten every step anyway, so the puck has no weight on the stick (limitation, §11.7).

**Keeping the puck out of the stick:** after contact, the puck's position is set so it ends the step on the surface, never inside the piece.

### 11.4 How each behavior comes out of it

- **Shots and flicks:** exit speed follows blade speed, up to the existing caps (blade 70, puck 100). Direction comes from the face angle plus friction. Same swing, same shot, every time.
- **Pushing and carrying:** a puck resting on the face just gets the blade's speed each step, so it moves with the blade.
- **Soft touches and receiving passes:** a puck hitting a still blade bounces back at 20% of its speed. If you pull the blade back as it arrives, the closing speed is lower and it settles. Nothing special is coded for this.
- **Lift:** the open face's normal points partly up, so a hit sends the puck up at the blade's tilt angle.
  - Lift comes from how hard the puck is hit or accelerated, not from blade speed alone. A steady carry with an open blade stays on the ice; a flick from the same blade lifts.
  - A closed or flat face keeps it down.
  - Works on the backhand with the opposite scroll, as settled in Q6.
  - **Calculated** (not measured) for a blade moving level at 40 studs/s into a resting puck:

| Scroll steps open | Launch angle θ | Launch speed | Upward speed | Peak height | Forward speed |
|---|---|---|---|---|---|
| 0 | 0° | 48 | 0 | on the ice | 48 |
| 1 | 12.5° | 46.9 | 10.1 | ~1.6 studs | 46 |
| 2 | 25° | 43.5 | 18.4 | ~5.2 studs | 39 |
| 4 | 50° | 30.9 | 23.6 | ~8.5 studs | 20 |

  - **Assumptions behind the table:**
    - **Gravity is 32.7 studs/s²**, not Roblox's default 196.2. The place was set to real gravity at our scale (1 stud ≈ 0.3 m) in Milestone 0; confirmed in Studio 2026-11-12.
    - **No drag on height.** Our drag only slows horizontal speed, by 15% per second.
    - **Launch speed falls as the face opens.** Only the part of the blade's motion that points into the face reaches the puck, so launch speed = 48·cosθ, not 48.
    - Upward speed = 48·cosθ·sinθ and peak = (upward speed)² / (2 × 32.7). Height therefore scales with sin²(2θ) and tops out at 45°.
  - A `LiftScale` number scales the upward part if this is too much or too little.
- **Flat-blade lift on very hard shots** (decided Q9): a flat blade lifts the puck a little when the hit is hard enough.
  - It's based on **closing speed**: how fast the blade and puck come together along the face. A carry has a closing speed near 0 however fast you skate, so carries and normal passes always stay on the ice.
  - `FlatLiftMinSpeed` (starting at **45** studs/s): below this a flat blade never lifts.
  - `FlatLiftMaxAngle` (starting at **8°**): the launch angle it ramps up to at the hardest possible hit (the blade speed cap, 70).
    - Calculated: a 70 studs/s hit at 8° peaks at ~2 studs.
  - An open blade uses whichever is larger, its own tilt or the flat-blade angle. A closed blade never lifts.
- **Grip assist** (`FaceGrip`): while the puck touches the face, its sliding along the face is slowed, like tape on a blade.
  - Without it, the puck slides off a straight blade as soon as you turn.
  - It only acts while touching. It never pulls the puck toward the blade, so pulling the stick away always releases the puck. No magnetism, no aim help (design decision 6).
  - 0 turns it off. **It starts at 0** (decided Q8: pure, like Puck). It's one constant in `Config`, so it can be raised during a playtest without a code change.
  - `FaceFriction` is separate and stays on. It's ordinary contact friction during a hit, not an assist.

### 11.5 Stages

Each stage ends with measured checks, then one playtest by you.

1. **Stage A, core contact:** detection, bounce, friction, all three pieces, Roblox stick–puck collisions off. Proves no tunneling and client/server agreement.
2. **Stage B, carry:** grip assist and its tuning.
3. **Stage C, lift:** the 3D normal and `LiftScale`.

### 11.6 Acceptance checks

Measured over MCP with your hands off Studio.

**Stage A**
1. **No tunneling:** blade sweeps at 20, 46 and 70 studs/s across a resting puck, 20 runs each at varied offsets: contact every time. Puck fired at a still blade at 100 studs/s: stopped every time. Same for the shaft.
2. **Agreement:** the M0 scripted shot gives the same result on client and server at 0 and 110 ms ping, with 0 or near-0 puck mispredictions.
   - Repeated with ±10 ms jitter and 0.5% packet loss (§11.10), 20 shots. **Pass criteria, written before the run (2026-11-12):**
     - **Clean network** (0 ms, and 110 ms without loss): at most 1 of 20 shots has any puck correction, and no correction is larger than 0.5 studs or 2 studs/s.
     - **Jitter + loss:** at most 2 of 20 shots have any puck or stick correction. No correction is larger than 1 stud or 5 studs/s (Milestone 0 saw up to 35 studs/s).
     - **After any correction,** the client's puck is within 0.1 studs of the server's 0.5 s later.
     - **The server's shot** stays inside the repeatability limits of check 3 in every condition.
   - Also reported: the server's stick input per tick against what the client sent for that tick, to confirm inputs aren't arriving late in normal conditions.
3. **Repeatable:** 10 identical swings give exit speeds within 1 studs/s and directions within 2° of each other.
4. **Speed mapping:** exit speed rises steadily with blade speed, within 10% of the formula in §11.3.
5. **Soft touch:** a 30 studs/s puck into a still blade rebounds at ≤ 7. With the blade retreating at 15, it rebounds slower.
6. **Pinned on the boards:** pressing the puck into the boards with the blade doesn't launch it, shake it or push it through.
7. **Stick unchanged:** still 0 stick mispredictions in sweeps and flips. This run also covers the leftover 110 ms check from part 1.
8. **Cost:** the added step time with 6 sticks is reported.

**Stage B**
9. **Straight carry:** push the puck 30 studs at 15 studs/s. It stays on the blade (gap < 0.1) with no hopping or shaking.
10. **Carry through a turn:** how far the puck slides along the blade in a full-speed 90° turn, at `FaceGrip` 0 and a few higher values. Reported for your tuning, not pass/fail.
11. **Release:** pulling the blade away leaves the puck behind every time.

**Stage C**
12. **Lift table:** measured launch angle and peak height at 0, 1, 2 and 4 steps, forehand and backhand, against the table in §11.4.
13. **Flat blade:** at 0 steps, peak height < 0.05 studs for any hit below `FlatLiftMinSpeed`, rising to the calculated ~2 studs at a 70 studs/s hit. Closed: < 0.05 at any speed.
14. **No hop while carrying:** an open blade pushing at ≤ 12 studs/s keeps the puck on the ice.
15. **In and out of "flat" (added 2026-11-13, §12.9):** the contact math uses the puck's resting height while it lies flat on the ice and its real height otherwise. Check for corrections or client/server mismatches at the moment it switches, in three cases:
    - a puck landing after a lift,
    - a bouncing puck,
    - a puck starting to lift off a closed blade.

### 11.7 Risks and limitations

- **Setting the puck's position each contact step** may not sit well with Roblox's prediction or smoothing. Checked first in stage A. Fallback: correct with velocity only.
- **Blade blocked by the boards:** our math assumes the blade moves as commanded. If the boards stop it, the contact is wrong for one step. Covered by check 6.
- **Other players' sticks** aren't simulated on your client yet (Milestone 5), so a puck touched by someone else will still correct on your screen. Not solved here.
- **The puck doesn't push the stick back.** If you want to feel the puck's weight on the stick, that's a later addition.
- **No puck spin from the stick** in this version.
- **Client and server math** can differ in the last decimal places on different CPUs. Roblox tolerates small differences; check 2 confirms it.

### 11.8 Files

- **New:** `Simulation/StickPuckContact.luau` (detection and response), called from `Simulation.step` after all sticks have moved and after the puck's drag, so the contact result is what the engine integrates.
- **`StickSim`:** publish each piece's start pose and motion for the step.
- **`Config`:** a `Contact` section (`Restitution`, `FaceFriction`, `FaceGrip`, `LiftScale`, `FlatLiftMinSpeed`, `FlatLiftMaxAngle`, sub-step count).
- **Collision groups:** only the `Puck`↔`Sticks` and `Puck`↔`Shafts` pairs are turned off. `Puck` keeps colliding with the ice, boards and `Skaters` (all four pairs are on today; checked in Studio 2026-11-12).
  - The handle is covered: it's in the `Shafts` group along with the lower shaft (`PlayerSetup`), and it's the third piece in our contact math.

### 11.9 Questions (answered 2026-11-12)

- ~~Q7.~~ **Decided: option C**, our own contact math. Conditions: turn off only the stick↔puck collision pairs (§11.8), and spell out how the server gets the stick's path (§11.10).
- ~~Q8.~~ **Decided: pure, like Puck.** The grip system is built, with `FaceGrip` as one constant set to 0.
- ~~Q9.~~ **Decided:** the table stands once its assumptions are stated (§11.4; gravity is 32.7). A flat blade lifts on very hard shots, with a speed threshold and a max angle.
- ~~Q10.~~ **Decided: three stages** with a playtest after each: core contact, carry, lift.

### 11.10 How the server gets the stick's path

**The client never sends a stick pose or a stick path.** It sends inputs only, and each side works out the stick from them.

- **What's sent:** the aim (an absolute point in reach space) and the blade-tilt step, through Roblox's Input Action System. The server clamps them.
- **How a tick is matched:** this is Roblox's Server Authority system, not our code.
  - The client runs its simulation ahead of the server and tags each tick's inputs.
  - The server runs the same `Simulation.step` for that tick with those inputs.
  - When the server's result for a tick comes back, the client compares it with what it predicted. If they differ, it rewinds to that tick and re-runs its steps.
  - So it's the first of your two options (inputs matched to ticks), handled by the engine. There's no pose history to replay.
- **Why the stick pose matches:** the pose at tick N is computed from tick N's input and the stick's state at tick N−1, by the same code on both sides. The contact math then reads that pose and the puck's state.
- **Evidence so far:** 0 stick mispredictions in sweeps and flips at 0 ms, and at 110 ms with ±10 ms jitter (Milestone 0), and again after part 1 at 0 ms.
- **What I haven't verified:** what the server does when an input arrives too late for its tick (a lag spike or a lost packet). I expect it re-uses the last input it has, and the client then gets corrected.
  - That would be a one-off correction during a network hiccup, not a steady disagreement like the one we measured in Milestone 0.
  - The correction re-runs the same contact math, so the puck ends up where the server has it.
  - Stage A measures this directly (check 2).
- **No lag compensation is needed here.** You hit a puck that your own client predicts, with a stick your own client predicts. Two players contesting the puck is different, and that's Milestone 5.

### 11.11 Stage A results (2026-11-12)

**Built:** `StickPuckContact` (new), each stick piece's motion published by `StickSim`, a `Contact` section in `Config`, and the two collision pairs turned off. The model is as planned in §11.3, with a horizontal contact normal for now (lift is stage C).

**Also changed:**
- `Simulation` now rejects non-finite aim values. Aim and tilt were already clamped on the server.
- `PuckSim` clears the puck's rocking while it lies flat on the ice (see findings).
- `DevTestHarness` gained a recorder and a puck launcher for these tests.

| Check | Result |
|---|---|
| 1. No tunneling | ✅ 60 of 60 live sweeps made contact: 20 each at blade speeds 18–21, 41–47 and 60–70 studs/s, at varied puck offsets. A puck fired at a still blade at 100 studs/s was stopped 20 of 20 times. A puck thrown at the shaft at 40 and 100 bounced off 20 of 20 times; the control throw with no stick in the way passed. |
| 2. Agreement, clean network at 0 ms | ✅ 60 scripted shots in three runs of 20: client and server gave the same result every time (92.76 studs/s at −67.47°), with 0 corrections on any shot. |
| 2. Agreement, 110 ms / jitter / loss | ⏳ **Not validly tested.** See "Lag setting" below. |
| 2. Server input vs client input per tick | ⏳ Not measured directly. Indirect evidence: 0 stick corrections in 60 sweeps and 60 shots. |
| 3. Repeatable | ✅ 20 identical swings: exit speeds within 0.01 studs/s and directions within 0.01° (limits were 1 studs/s and 2°). |
| 4. Speed mapping | ⚠ Partly. In an offline run of the module with a square hit, exit speed matches the formula exactly (24.0, 55.2 and 84.0 for blade speeds 20, 46 and 70). Live sweeps gave exit speeds of 21–27, 49–60 and 72–90: 1.15–1.3× the blade's center speed. The live number isn't isolated to 10% because the blade also turns during a sweep, which adds speed at the contact point. |
| 5. Soft touch | ✅ A 30 studs/s puck into a still blade rebounded at 5.3–6.5 (limit 7), 20 of 20. Retreating blade checked offline only: the puck leaves at 3 studs/s relative to a blade retreating at 15, against 6 for a still blade. |
| 6. Pinned on the boards | ⚠ Partly. Pressed between the blade's face and the boards, the puck squirted out sideways at up to 14 studs/s. It was never pushed through (its edge stayed 0.07 inside the board face) and there were 0 corrections. **But it hopped about 1 stud into the air** on the way out. |
| 7. Stick unchanged | ✅ at 0 ms: 0 stick corrections in 60 sweeps (which cross the forehand/backhand flip) and 60 shots. ⏳ at 110 ms: not validly tested. |
| 8. Cost | Typical step (no stick near the puck): 0.005 ms. One stick on the puck: 0.026 ms. Worst case, 6 sticks crowded on the puck: 0.15 ms. Measured in Studio's edit mode. |
| Risk: setting the puck's position | ✅ No problem seen: 0 corrections on contact with it on. |
| Input clamping | ✅ The server received aim (50, 0.8) and tilt −99 and used the legal maximums (blade within 0.02 studs of the legal target, tilt −4). NaN, infinity and wrong types are ignored. |

**Findings outside the contact model:**
- **Lag setting.** Studio's scriptable lag setting (`IncomingReplicationLag`) added no measurable delay: server-to-client updates took ~32 ms with it at 0.055 and at 0. Jitter and packet loss can't be set from a script at all.
  - So the "110 ms" run in this session (0 corrections in 20 shots) proves nothing, and the 110 ms stick runs in part 1 and Milestone 0 are in doubt if they used the same setting.
  - To close check 2: switch on Studio's network simulator by hand (110 ms, ±10 ms jitter, 0.5% loss), then the same 20-shot series is re-run against the pass criteria in §11.6.
- **A gliding puck gets small corrections with no stick involved.** Lying flat on the ice, Roblox's resting contact rocks the puck a little each step (about 1.5 rad/s and 0.14 studs/s up and down), and client and server drift out of phase.
  - Before the fix: about half of all glides had a correction (rotation up to 8 rad/s, velocity up to 0.3 studs/s, no position error).
  - Fix in `PuckSim`: clear the rocking and the leftover vertical speed each step while the puck lies flat. After it: 0 of 60 shots had a correction. A plain glide test still showed a small rotation-only correction in 3 of 12 glides.
- **A slow puck sinks slightly into the ice:** up to ~0.045 studs when sliding at 16 studs/s or less. It's there with or without the fix above. Not fixed.
- **A puck hitting the boards at 80+ studs/s** pops up and tumbles, and client and server disagree about the bounce (corrections of 12 studs/s and more). That's Roblox's puck–board collision, not the stick. Not fixed; it belongs with rink and puck work.

**Not done:** the stage A feel playtest.

### 11.13 Stage B results: carry (2026-11-14)

(Out of number order so it sits next to the stage A results.)

**Built:** `Config.Contact.FaceGrip`, set to **0** (Q8). While the puck is pressed on a flat face of the blade, its sliding along the face dies off at `FaceGrip` per second (5 means the sliding speed drops by ~63% every 0.2 s).
- It only changes the puck's speed along the face. It can't pull the puck toward the blade.
- It applies to the blade's two faces only, not to the toe, heel, shaft or handle.
- At 0 the code path is skipped, so stage A behavior is unchanged.

**How it was measured:**
- **Live:** Studio play mode, scripted inputs, server-side recording, with the network simulator on (ping ~120 ms). Only run at `FaceGrip` 0.
- **Offline:** the contact module run by hand in edit mode with the real blade poses, the blade only (no shaft), the stick held at a fixed aim, and the skater's velocity always pointing where it faces. Used to compare `FaceGrip` values. It agrees with the live turn at 0 (puck lost at 13° offline, 15–20° live).

| Check | Result |
|---|---|
| 9. Straight carry | ✅ Live, blade pulled back on the forehand (aim 0.4, 0.2; face 10° off square): carried 42.8 studs at 15 studs/s. Gap 0.005 the whole way (limit 0.1), the puck moved 0.009 along the blade, no hop (height steady at 0.072 at cruise), speed changed by at most 0.16 studs/s between frames. 2 spin-only puck corrections (the known rocking issue). |
| 10. Carry through a turn | Reported below. |
| 11. Release | ✅ Live: braking left the puck behind at once (gap 0.25 after 0.1 s, 3.6 after 0.5 s; the puck kept 14.6 of its 15 studs/s). Offline, the result is identical at `FaceGrip` 0 and 40. |

**Finding 1: a straight push only holds when the face is close to square.**
- The ordinary contact friction (`FaceFriction` 0.3) holds the puck on a face up to ~17° off square. That covers the pulled-back poses (8–17°) and the far sides.
- With the stick extended, the face is turned 30–65° inward (§10.3, the toe follows the hands line). At `FaceGrip` 0 the puck slides to the heel and is left behind:

| Pose (aim) | Face off square | `FaceGrip` 0 | 5 | 20 |
|---|---|---|---|---|
| Pulled back (±0.4, 0.2) | 10–14° | kept, no slide | kept | kept |
| Extended, forehand (0.7, 0.5) | 32° | lost off the heel after 1.6 s | kept, slid 0.22 | kept, slid 0.07 |
| Extended, backhand (−0.7, 0.5) | 40° | lost off the heel after 1.3 s | kept, slid 0.35 | kept, slid 0.11 |

(Offline, 30 studs at 15 studs/s. The blade is 1.1 long, so the puck starts 0.55 from either end.)

**Finding 2 (check 10): grip barely helps in a turn.** Full-speed (25 studs/s) 90° turn with the stick held still. The number is how far into the turn the puck leaves the blade; it always leaves off the toe.

| Pose, turn direction | `FaceGrip` 0 | 5 | 10 | 20 | 40 |
|---|---|---|---|---|---|
| Forehand pulled back, turning toward the puck | 13° | 15° | 18° | 23° | 30° |
| Forehand extended, turning toward the puck | 25° | 28° | 28° | 33° | 40° |
| Backhand extended, turning toward the puck | 33° | 33° | 35° | 38° | 45° |
| Any pose, turning away from the puck | 1–4° | same | same | same | same |

- Live at 0 (forehand pulled back, turning toward the puck): the puck slid 0.4 studs along the blade by 11° and was off the toe by 20°.
- Why: the turn needs the puck to change direction at about 65 studs/s² (25 studs/s × 150°/s). A face that doesn't turn into the puck can't supply that, and grip only slows the slide.
- Turning away, the blade simply moves off the puck. Grip can't act because it never pulls.
- So no `FaceGrip` value in this range carries the puck through a turn with a still stick. The player has to turn the blade into the turn and cup the puck, as in Puck.

**Recommendation:** keep `FaceGrip` at 0 for the playtest. If straight pushes with the stick extended feel too slippery, try 5: it fixes those and changes turns very little.

**Not done:**
- Live runs at `FaceGrip` above 0 (the turn table is offline only).
- A carry where the stick moves during the turn, which is how a player would do it. That's for your playtest.
- The stage B feel playtest.

### 11.14 Stage C results: lift (2026-11-14)

**Built** (`StickPuckContact`, `Config.Contact`):
- **Open face:** on a flat face of the blade, the contact uses the face's real 3D direction. The puck leaves at the face's lean angle, and only the part of the blade's motion that points into the face reaches it (§11.4).
- **Flat face, very hard hit:** above `FlatLiftMinSpeed` (45) closing speed, the launch angle ramps up to `FlatLiftMaxAngle` (8°) at the blade's speed cap (70).
- **Closed face:** a puck lying on the ice is hit exactly as in stage A (no lift, no loss of speed). A puck in the air is knocked down.
- **`LiftScale`** (1) scales the upward part.
- Toe, heel, shaft and handle contacts stay horizontal.
- A small hop is swallowed: an upward kick under 1 stud/s is cleared by the existing "lying flat" rule in `PuckSim`.

**The face lean is not 12.5° per step.** Since the tilt rework (§12), a scroll step rolls the whole stick, and the lean that results depends on the pose: 7–10° at one step, 14–20° at two, 32–45° at four. The table in §11.4 assumed 12.5°, 25° and 50°, so the peaks below are compared with the formula at the real lean.

**Check 12, lift table.** Offline: blade moving level at 40 studs/s, square into a resting puck.

| Pose | Steps open | Face lean | Upward speed | Forward speed | Peak height |
|---|---|---|---|---|---|
| Forehand pulled back (0.4, 0.2) | 1 | 7.8° | 6.5 | 47.1 | 0.6 |
| | 2 | 16.1° | 12.8 | 44.3 | 2.4 |
| | 4 | 36.4° | 22.9 | 31.1 | 7.8 |
| Backhand pulled back (−0.4, 0.2) | 1 | 6.5° | 5.4 | 47.4 | 0.4 |
| | 2 | 13.5° | 10.9 | 45.4 | 1.7 |
| | 4 | 31.6° | 21.4 | 34.8 | 6.8 |
| Forehand mid (0.6, 0.45) | 4 | 43.2° | 24.0 | 25.5 | 8.6 |
| Backhand mid (−0.6, 0.45) | 4 | 40.1° | 23.7 | 28.1 | 8.4 |

- Upward and forward speeds match the §11.4 formulas (48·cosθ·sinθ and 48·cos²θ) to the decimal shown.
- Forehand opens with scroll down, backhand with scroll up (Q6). The opposite scroll gave no lift in every case.

**Live** (Studio play mode, ping ~120 ms, 20 push shots at a blade speed of about 20 studs/s: stick pulled back, then pushed straight out through a resting puck; each case twice):

| Shot | Face lean at contact | Launch angle | Peak height (server) | Peak on the client |
|---|---|---|---|---|
| Forehand, 0 steps | 0° | 0° | on the ice | same |
| Forehand, 1 open | 8.5–9° | 6.9° | 0.15–0.16 | same |
| Forehand, 2 open | 17.5–18° | 15.8° | 0.64–0.69 | same |
| Forehand, 4 open | 38–40° | 36.5–36.8° | 2.2 and 3.5 | same |
| Forehand, 4 closed | −37° | 0° | on the ice | same |
| Backhand, 0 steps | 0° | 0° | on the ice | same |
| Backhand, 1 open | 7.3–7.9° | 5.8° | 0.11 | same |
| Backhand, 2 open | 15–16.5° | 12–14° | 0.52 | same |
| Backhand, 4 open | 35–37° | 33° | 2.1 and 2.5 | same |
| Backhand, 4 closed | −32 to −35° | 0° | on the ice | same |

- The launch angle reads 1–2° under the face lean because it was sampled one frame after the hit, when gravity had already acted.
- Client and server peaks agreed to 0.01 studs on all 20 shots.
- The two 4-open forehand shots differ (2.2 and 3.5) because the first one's blade was moving faster at contact (30 against 20).

| Check | Result |
|---|---|
| 12. Lift table | ✅ Offline matches the formulas; live launch angles follow the face lean on forehand and backhand. |
| 13. Flat blade | ✅ Offline: no lift at 20, 30 and 44 studs/s; peak 0.03 at 50, 0.5 at 60 and 1.95 at 70 (calculated ~2). Closed: no lift at 20, 40 and 70. Live: flat and closed shots stayed on the ice at ~20 studs/s. ⏳ Not run live above 45; a push shot doesn't reach that closing speed. |
| 14. No hop while carrying | ✅ Live, forehand fully open (lean 44.6°), face square to travel, carried 34 studs at 12 studs/s: the puck stayed on the blade, its height never rose more than 0.023 above rest, 0 corrections. Offline: no hop at 6, 12 and 25 studs/s or while accelerating at 26 studs/s². |
| 15. In and out of "flat" | ⚠ Partly. See below. |

**Check 15 detail** (from the 20 live shots, 12 of them lifted):
- **Leaving the ice:** 0 corrections of any kind at launch, on all 20 shots.
- **Landing after a lift:** no position or speed corrections. Spin-only corrections just after landing on about 6 of 12 lifted shots (1.2–8.6 rad/s).
- **Bouncing:** landings bounced 0.00–0.15 studs. One spin-only correction happened during a bounce.
- **Lifting off a closed blade:** doesn't apply as built. A closed blade never lifts a puck off the ice.
- Position and speed corrections did appear 2–3 s after the shot (up to 0.08 studs and 3 studs/s), when the puck reached the boards. That's the known board-bounce issue (§11.11), not the stick.
- So the flat/not-flat switch causes no position errors, but landings add to the known spin corrections (§12.9).

**Findings:**
- **An open blade pops the puck up whenever it runs into it, not only on a flick.** Offline, a fully open blade skating into a resting puck: peak 0.16 studs at 6 studs/s, 0.67 at 12, 3.0 at 25. At one step open: 0.01, 0.04 and 0.22. A steady carry never hops. This follows from the plan (lift comes from how hard the puck is hit), but it means receiving a pass or picking up a loose puck with a wide-open blade will lift it.
- **An open blade is turned off square in some poses.** Pulled back on the forehand at 4 steps open, the face points 28° off the direction of travel (the tilt swing, §12), so on a straight push the puck slides off the toe in about 0.7 s. That is the stage B finding again (§11.13), not lift. At (0.8, 0.5) the same blade is square and carries.
- **A carried puck's speed reads about 2% under the blade's** with a wide-open face (11.89 against 12.13). Its position stays on the blade; only the released speed is slightly low.

**Not done:**
- The flat-blade hard-hit lift, live.
- Lift when the stick itself is swung upward (aim past `LiftStart`).
- An open blade hitting a puck that's already in the air.
- The stage C feel playtest.

### 11.12 How other players' sticks are shown (answered 2026-11-12)

- **What's sent today:** the server simulates every stick and replicates the stick parts' positions to the other clients through Roblox's normal replication. Other players' inputs are not forwarded, and part 1 added nothing here. Your client only simulates your own skater and stick.
- **Delay and smoothing:** remote sticks are drawn from the server's replicated state, so they are behind by at least the server-to-you delay plus whatever smoothing Roblox applies. **The amount hasn't been measured.** Everything so far was tested with one client.
- **The mismatch is real.** Your client predicts the puck ahead of the server, while remote sticks are drawn in the past.
  - Since stage A, your client applies no remote stick to the puck at all. When another player hits the puck, it keeps its old path on your screen until the server's result arrives (about one round trip later), then corrects. Their stick may visibly not have reached the puck yet.
  - Before stage A, the predicted puck could also collide with the delayed copy of their stick on your client, which would produce hits that never happened on the server.
- **Milestone 5** forwards other players' inputs so your client simulates their sticks too. That narrows the gap but can't close it: their inputs still reach you late, so a contested puck will still correct sometimes. It needs a two-client test to measure, which hasn't been run.

---

## 12. Plan: full-tilt poses, the scroll rolls the whole stick (2026-11-13)

**Status: built and playtested 2026-11-13 (§12.9). You: "incredible work." Pose and prediction checks pass. Open: tilted backhand shots get small puck corrections (§12.9, live shot run).**

### 12.1 Your request

At full tilt our stick doesn't look or handle like Puck's, which makes carving with the puck hard. In Puck the scroll rolls the **whole stick around the shaft**, not the blade around its own long axis. Neutral (0 scroll) stays as it is. Contact math and input handling aren't touched.

Naming note: the request mentions `computeStickCFrame()` and `STICK_ROLL_TRIM`. We have neither. The pose is built in `StickSim.computeTarget` (blade) and `StickSim.shaftTargets` (shaft and handle), and there is no roll trim. This plan assumes those are what you meant.

### 12.2 What we do today (measured 2026-11-13, target math)

| Aim | Scroll step | Shaft lie to the ice | Blade yaw vs shaft, from above | Forward face tilt |
|---|---|---|---|---|
| Forehand, mid reach (0.6, 0.45) | 0 | 37.9° | 0° | 0° |
| | ±4 | 38.0° | 0° | 50° |
| Backhand, mid reach (−0.6, 0.45) | 0 | 45.1° | 0° | 0° |
| | ±4 | 45.1° | 0° | 50° |
| Forehand, max reach | ±4 | 28.2° | 0° | 50° |
| Forehand, pulled in (0.3, 0.2) | ±4 | 63.7° | 0° | 50° |

So the scroll changes **only** the face tilt. The blade's direction and the shaft's angle don't move at all (≤ 0.2°). That matches what you described: the blade keeps pointing where it did and the shaft barely moves.

### 12.3 What the Puck references show

From `reference_images/full-blade-tilt-fh.png`, `full-blade-tilt-bh.png` and `max_reach_blade_on_ice.png`. These are my readings of three stills, not measurements.

- **Neutral:** the blade continues the shaft's line and stands upright. Same as ours.
- **Full forehand tilt:** the blade kinks sideways off the shaft's line toward the puck and leans over it. We see its broad back face from above, so the front face points down at the ice.
- **Full backhand tilt:** the blade looks short and thin and nearly continues the shaft. The stick looks lower and longer.
- Puck's stick is one rigid piece. Rolling a rigid stick around its shaft does three things at once, because the blade is angled to the shaft:
  1. the face leans (what we have today),
  2. the blade swings sideways, so from above it's no longer in line with the shaft,
  3. the toe would dig into the ice, so the shaft has to drop lower to keep the blade's bottom edge flat on the ice.
- We do 1 and skip 2 and 3.

**What I can't confirm from stills:** your notes say that at full backhand the blade ends up nearly *in line* with the shaft from above. The rigid-roll math says it should kink 20–30° off the line in both directions. It may be the camera angle in that screenshot, or Puck may treat the two directions differently. See Q11.

### 12.4 Proposal

Replace the blade-only roll with one rigid roll of the whole stick about the shaft line, then let the shaft drop so the blade's bottom edge stays on the ice.

- **One number drives it:** the roll angle φ = scroll steps × 12.5°, as today. Each step is a fraction of the full pose, so tilting stays continuous. At φ = 0 every formula gives today's pose exactly.
- **The blade's center stays on the aim point.** The mouse still puts the blade where it does today.
- **Predicted poses at full scroll** (φ = 50°), from the rigid-roll formulas:

| Aim | Shaft lie (today → new) | Blade yaw vs shaft, from above | Face tilt (today → new) |
|---|---|---|---|
| Max reach | 28° → 19° | 21° | 50° → 46° |
| Mid reach | 38° → 27° | 28° | 50° → 43° |
| Pulled in | 64° → 53° | 44° | 50° → 28° |

- **Direction:** closing a face swings the toe toward that face's side, so the blade wraps around the puck and leans over it. Opening swings the toe away and lays the face back. The Q6 rule stays: the roll stays with the stick across the forehand/backhand flip, so the same scroll closes one side and opens the other.
- **The shaft drops** by lowering its top end with the roll, about 0.9 studs at full scroll at mid reach. The hands aren't drawn yet, so nothing visibly detaches. When arms are added they follow that point.

### 12.5 What changes for play

- **The blade's direction now changes with scroll** (up to ~28° extended). That's the point: a closed blade cups the puck in a turn. It also changes where a shot goes at a given tilt.
- **Less face tilt near the body.** With the shaft steep, rolling it mostly turns the blade and hardly leans it (28° instead of 50° pulled in). Real sticks do this too. It will make close-in lifts weaker in stage C. See Q13.
- **The contact model's math is untouched,** but it reads the blade's pose, so its results shift. All stage A checks get re-run.

### 12.6 Steps

1. **Debug readout (F2):** per scroll step, show the shaft's lie, the blade's yaw vs the shaft, and the roll. No behavior change.
2. **"Before" screenshots** at full forward and full backhand from a fixed camera, matched to the two Puck stills.
3. **Build** the roll in `computeTarget` and `shaftTargets`. Config: one constant for how much the shaft's top end drops, one to scale the sideways swing (so both can be tuned by eye against Puck).
4. **Measured checks** (below), then "after" screenshots from the same camera.
5. **Your playtest:** carving and turning with the puck at full tilt.

### 12.7 Acceptance checks

1. **Neutral unchanged:** at 0 scroll the blade, shaft and handle poses differ from today's by ≤ 0.01 studs and ≤ 0.05° across the aim grid.
2. **Continuous:** each scroll step moves the pose by a similar amount; no jump between any two steps, at any aim.
3. **On the ice:** the blade's lowest edge stays within 0.02 studs of today's clearance at every step and aim. Neither end digs in or floats.
4. **Connected:** blade, shaft and handle still overlap at every step and aim (heel gap ≤ today's).
5. **Flip:** sweeping across the middle at full tilt, the largest blade turn per 0.02 of lateral is reported against today's 17.9°.
6. **Prediction:** 0 stick mispredictions in tilted sweeps and flips.
7. **Contact stage A re-run:** no tunneling, client = server on the scripted shots, repeatability, at full tilt both ways as well as neutral.

### 12.8 Questions

- **Q11. Which scroll direction and side is each Puck still?** For `full-blade-tilt-fh.png` and `full-blade-tilt-bh.png`: is the stick on its forehand or backhand side, and was it scrolled fully up or fully down? With that I can check the roll direction and whether Puck really treats the two ends differently. A short clip scrolling end to end with the stick held still would settle it.
- **Q12. Shaft:** drop the shaft's top end with the roll (recommended, matches "lies lower and reaches farther out"), or keep the shaft fixed on the hands point and only move the blade?
- **Q13. Face tilt near the body:** accept the weaker tilt when pulled in (true to a rigid stick, recommended to start), or boost the roll there so the face still reaches 50°?
- **Q14. Blade shape:** our blade is short and tall (1.1 × 0.3) next to Puck's long, low one, and has no angled heel. Changing it also changes the contact footprint. Keep it out of this step (recommended) and do it right after?

**Answers (2026-11-13):**
- **Q11:** `full-blade-tilt-fh.png` is the forehand scrolled fully up; `full-blade-tilt-bh.png` is the backhand scrolled fully down. Under our Q6 rule both of those are the **closed** face, so the two stills show the same roll seen from each side. There's no Puck reference for the open face yet.
- **Q12:** drop the shaft's top end with the roll, to see how it feels.
- **Q13:** accept the weaker face tilt near the body.
- **Q14:** blade shape comes later, as its own step.

### 12.9 Results (2026-11-13)

**Built:**
- `StickSim.computeTilt` (new): turns the aim and scroll step into the face lean, the blade's sideways swing and the shaft drop, using the rigid-roll formulas.
- `computeTarget` uses it for the blade; `shaftTargets` takes it for the shaft and handle.
- `Config.Stick`: `TiltSwingScale` and `TiltShaftDrop`, both 1 (what a rigid stick does; 0 turns that part off).
- `DebugOverlay`: the F2 readout gained a tilt line (scroll step, roll, shaft lie, blade vs shaft, face lean).
- Contact math and input handling: not touched.

**Measured (target math, fresh module, edit mode):**

| Aim | Scroll | Shaft lie | Blade vs shaft, from above | Face lean | Toe direction (0° = straight ahead) |
|---|---|---|---|---|---|
| Forehand mid (0.6, 0.45) | 0 | 37.9° | 0° | 0° | 53° right |
| | up 4 (closed) | 26.2° | 28.1° | 43.2° | 25° right |
| | down 4 (open) | 26.2° | 28.1° | 43.2° | 81° right |
| Backhand mid (−0.6, 0.45) | 0 | 45.1° | 0° | 0° | 42° left |
| | down 4 (closed) | 32.0° | 32.8° | 40.1° | 9° left |
| | up 4 (open) | 32.0° | 32.8° | 40.1° | 75° left |
| Forehand max reach | ±4 | 18.9° | 21.2° | 46.4° | |
| Forehand pulled in (0.3, 0.2) | ±4 | 50.3° | 37.9° | 35.5° | |
| Backhand pulled in (−0.3, 0.2) | ±4 | 71.6° | 40.5° | 32.2° | |

- Closed, the toe swings forward around the puck on both sides. At full backhand closed the blade points almost straight ahead, which is why it looks short and nearly in line with the shaft in the Puck still.
- The shaft's line passes about 1.0 studs below the hands point at full scroll (mid and max reach), 0.09 at one step.

| Check (§12.7) | Result |
|---|---|
| 1. Neutral unchanged | ✅ At 0 scroll the lean, swing and drop are exactly 0, so the pose code takes the same path as before. Spot values match the §12.2 readings (lie 37.9°, toe 53.3°). Not diffed against the old module across the whole grid. |
| 2. Continuous | ✅ Each scroll step turns the blade 12.5–13.9° at every aim on the grid (21 laterals × 9 depths). |
| 3. On the ice | ✅ The blade's lowest corner is 0.020 studs above the ice (the clearance) at every aim and step, and its long axis is level (0.00000). Lifted poses (past `LiftStart`) weren't in this grid. |
| 4. Connected | ✅ The shaft still starts at the heel. Shaft and handle overlap by at least 0.037 at every aim and step. |
| 5. Flip | ✅ Largest blade turn per 0.02 of lateral at full tilt: 1.7° at max reach, 1.8° at 0.45, 6.6° at 0.3, 14.9° at 0.2, 18.5° fully pulled back. Neutral is 17.9° there, so the tilt adds at most 0.6°. |
| 6. Prediction | ✅ 0 stick or skater corrections in 12 s of live sweeps across the flip at full tilt both ways (±4 steps, at depth 0.5 and 0.15). |
| 7. Contact at full tilt | ⚠ Partly. See the live shot run below. This was a new push-shot script, not the stage A series, so it isn't a like-for-like re-run. |

**Screenshots:** edit-mode previews of the pose math (plain blocks, camera at eye height), before and after, were taken for full backhand closed and full forehand closed. They aren't in-game captures.

**Worth knowing while you playtest:**
- Fully pulled in on the backhand, the shaft is nearly upright (80°), so the scroll there is mostly a blade turn (up to ~40°) with little lean (32°).
- The existing pulled-back leftovers (§10.7) are unchanged.

**Playtest (you, 2026-11-13):** "incredible work."

**Live shot run (2026-11-13, one client, Studio play mode):** 36 push shots. The stick is pulled back, then pushed straight out through a resting puck at about 21 studs/s. 6 shots each at 0, +4 and −4 steps, on the forehand and the backhand side.

| | Contact made | Client = server (peak speed and direction) | Shots with a puck correction |
|---|---|---|---|
| Neutral, both sides | 12 of 12 | 12 of 12 | 0 |
| Forehand, ±4 steps | 12 of 12 | 10 of 12 (the other two differ by ≤ 0.03 studs/s, 0.08°) | 0 |
| Backhand, ±4 steps | 12 of 12 | 8 of 12 (differences up to 0.55 studs/s and 1.9°) | 5 |

- No tunneling and no hops (puck height never changed).
- No stick corrections on any shot.
- The backhand corrections were small: position up to 0.11 studs. The reported velocity difference was up to 3.2, but my script lumped spin and speed together, so that number may be spin.
- Neutral and tilted forehand shots had no corrections at all under this lagged network.
- **Cause not found.** My guess: a leaning blade's contact line depends on the puck's exact height, and the puck's height already differs slightly between client and server (§11.11, the rocking finding). If so, it was there before this change too, since stage A was only measured with a flat blade. Not tested against the old tilt code.
- **Network:** Studio's network simulator was on for this run (you confirmed): 55 ms each way, ±10 ms jitter, 0.5% packet loss. So the limit that applies is the jitter-and-loss one in §11.6: at most 2 shots in 20 with a correction, none over 1 stud or 5 studs/s. Sizes are inside it. The count is 5 in 36 overall (about 3 in 20), all of them tilted backhand shots, so it's slightly over and oddly clustered.
- **Your playtest under the same network:** no drastic issues seen on the backhand.
- **Shot direction now depends on tilt,** as expected: e.g. the same forehand push went −14° at neutral and +14° at ±4 steps.

**Follow-up run (2026-11-13, same lagged network, 52 more push shots with each corrected property logged):**

| Shots | With a puck correction | What was corrected |
|---|---|---|
| Forehand, full tilt (12) | 0 | |
| Backhand, neutral (8) | 2 | spin only (about 3.2–3.5 rad/s) |
| Backhand, closed, −4 steps (16) | 3 | position 0.10–0.13 studs, speed 0.3–0.7 studs/s |
| Backhand, open, +4 steps (16) | 4 | three spin only (about 3.1–3.3 rad/s), one position 0.17 studs |

- **It isn't the tilt.** Neutral backhand shots get corrected too, and the first half of this run had 0 corrections in 16 tilted backhand shots while the second half had 7 in 16. A steady math disagreement wouldn't come and go like that.
- **Over half are spin-only** corrections of about 3 rad/s. That matches the puck-rocking finding in §11.11, which happens with no stick involved.
- **Everything is small:** no position correction over 0.17 studs, no speed correction over 0.7 studs/s. The §11.6 lagged limits are 1 stud and 5 studs/s.
- **The count is still over the limit:** across both runs, 14 of 88 shots (about 3 in 20, limit 2 in 20).
- **Unexplained: it only happens on the backhand side.** 0 of 30 forehand shots against 14 of 58 backhand shots.
- **Client and server still agree on the shot itself:** peak speed and direction matched to within 0.2 studs/s and 2° on every shot.
- **Not separated yet:** how much of this is the simulated packet loss and jitter. That needs the same series with the network simulator off.
- **A planned A/B (swing and drop switched off) didn't work:** changing `Config` from the test script doesn't reach the running game's copy, so both halves ran the normal settings. Some shots in the second half were faster (31–33 studs/s instead of 21) because my test script's input timing isn't exact; client and server agreed on those too.

**Clean-network run and cause (2026-11-13, network simulator off, 52 push shots with frame-exact input):**

| Shots | With a puck correction | What was corrected |
|---|---|---|
| Forehand, neutral (6) | 0 | |
| Forehand, ±4 steps (12) | 1 | spin only |
| Backhand, neutral (10) | 3 | spin only |
| Backhand, open, +4 steps (12) | 0 | |
| Backhand, closed, −4 steps (12) | **8** | position 0.10–0.13 studs, speed 0.26 studs/s |

- **This corrects the earlier conclusion: it is a real disagreement, and it does involve the tilt.** With no lag at all, the closed backhand shot was corrected 8 times in 12. That fails the clean-network limit (1 in 20), though each correction is small.
- **What happens:** a tilted shot has two possible results a hair apart (25.23 studs/s at −18.1°, or 25.10 at −18.7°), and client and server don't always land on the same one. Neutral shots have one result every time (0.00 spread).
- **Cause, confirmed by experiment:** the contact math reads the puck's exact height to find where a leaning blade's face is. A puck lying on the ice sits at slightly different heights on client and server (0.078–0.090; the sinking and rocking findings in §11.11). With a flat blade the height doesn't matter; with a leaning one, a few thousandths of a stud decides which step the contact lands in.
- **Experiment:** I temporarily made the contact math use one fixed height while the puck lies flat on the ice, and re-ran 38 tilted shots. Position corrections: **0 of 38** (0 of 16 on the closed backhand). Every repeat of a shot gave one result, and client matched server on all 38. The change has been taken back out; Studio matches the committed scripts.
- **So it's older than the tilt rework.** The old blade-only tilt leaned the face more (50°), and stage A was only measured with a flat blade.
- **Still there with the experiment in:** spin-only corrections of about 3 rad/s in 6 of 38 shots. That's the puck rocking on the ice (§11.11), not the stick.
- **Proposed fix (needs your OK, it's a contact-math change):** keep the experiment's change. While the puck lies flat on the ice (the same test `PuckSim` already uses), the contact math uses the puck's resting height instead of its measured one. Airborne pucks still use the real height, so stage C lift isn't affected.

**Fix applied (2026-11-13, your decision):** the change from the experiment is in `StickPuckContact` for good. Your conditions:
1. **Re-run under the real network simulator** (55 ms each way, ±10 ms jitter, 0.5% loss): the 38-shot experiment was run with the simulator **off**. Results of both runs with the final code are below.
2. **Resting height comes from the puck's size:** half the puck part's thickness (`puck.Size.X / 2`, its cylinder axis), not a fixed number. The ice is taken to be at y = 0, as the rest of the puck code already assumes.
   - Still fixed numbers that would need to change with the puck's scale: `Config.Puck.Radius`, `HalfHeight` and `FlatOnIceY`.
3. **Puck rocking is logged as its own open issue** (below).
4. **Stage C tests for switching in and out of "flat"** are added as check 15 in §11.6.

**Open issue: puck rocking on the ice.** Lying flat, the puck rocks and sinks slightly under Roblox's resting contact, and client and server drift apart (§11.11). It shows up as spin-only corrections of about 3 rad/s on roughly 1 shot in 6, with or without a stick involved. The fix above stops it from affecting stick contact; it does not fix the rocking. Not started. It belongs with rink and puck work.

**Final code, clean network (2026-11-13, simulator off, 38 tilted push shots):** 0 position corrections (0 of 16 on the closed backhand). Client matched server on all 38, and every repeat of a shot gave one result. 9 shots had a spin-only correction of about 3 rad/s (the rocking issue above).

**Final code, lagged network (2026-11-13; simulator on at 55 ms each way, ±10 ms jitter, 0.5% loss; measured ping 120–123 ms):** 50 push shots: 38 tilted (both sides, both directions) and 12 neutral.

| | Result |
|---|---|
| Position or speed corrections on the puck | **0 of 50** (was 5 of 12 on tilted backhand shots before the fix, same network) |
| Stick or skater corrections | 0 of 50 |
| Spin-only puck corrections (about 3 rad/s) | 9 of 50, on tilted and neutral shots alike |
| Client = server, peak speed and direction | 48 of 50 exact. The other two are neutral forehand shots that differ by 0.05 studs/s with no correction reported; most likely my once-per-frame sampling of the peak. |
| Contact made | 50 of 50 |

- **Against the §11.6 lagged limits:** no correction came near the size limits (1 stud, 5 studs/s). On the count limit (at most 2 shots in 20 with any correction), it passes if spin-only corrections are left out (0 in 50) and fails if they're counted (9 in 50, about 4 in 20). All of those are the puck-rocking issue above.
- **One odd shot:** a forehand closed shot went sideways at 18.7 studs/s instead of forward at 26.7. Client and server agreed on it and nothing was corrected, so it was the input, not a mismatch. **Cause (you, 2026-11-13):** you accidentally moved the mouse in the playtest window during that shot.
- **Not measured:** whether the client's puck is within 0.1 studs of the server's 0.5 s after a correction (§11.6). There were no position corrections to measure it on.

**Closed (you, 2026-11-13): "This is done."** The contact fix is accepted. Puck rocking stays open as its own issue. **Next: contact stage B (carry), §11.5.**

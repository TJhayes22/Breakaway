# Milestone 1 plan: rink and puck

_Written 2026-11-14. **Status: Q15–Q19 answered the same day (§8). Stage 1 built, measured (§9), playtested and committed 2026-11-16 (board bounce lowered to 0.2). Stage 2 built and measured 2026-11-16 (§10); its playtest is not done yet. Stage 3 not started.**_

Milestone 0b (the stick–puck contact model: core contact, carry, lift) is finished and committed. Milestone 1 in `PUCK_GAMEPLAY_RESEARCH.md` §8.5 is next:

> Ice, boards, goals, puck. Puck glides, bounces off boards believably, never tunnels at max speed.

## 1. What exists today

- **Rink:** the Milestone 0 spike rink. A 160 × 70 stud sheet of ice, four straight boards (4 studs high, 2 thick), four panes of glass above them (8 high, 0.4 thick), a center line. No rounded corners, no goals, no markings.
- **Puck:** a Roblox cylinder (0.5 across, 0.17 tall). Roblox's physics handles it against the ice, boards, glass and skaters. Our code adds drag, a speed cap, and the stick contact.

## 2. Known problems (all measured or reported earlier)

| Problem | Where it was found |
|---|---|
| The puck sometimes goes through the boards at high speed. | Your playtest, 2026-11-13. |
| A puck hitting the boards at 80+ studs/s pops up and tumbles, and client and server disagree about the bounce (corrections of 12 studs/s and more). Today's lift run saw corrections up to 3 studs/s at the boards at ~25 studs/s. | `STICK_DESIGN.md` §11.11, §11.14 |
| A puck lying on the ice rocks slightly, which causes small spin-only corrections. Landings after a lift add more. | §11.11, §12.9, §11.14 |
| A slow puck sinks up to ~0.045 studs into the ice. | §11.11 |
| A puck pinned between blade and boards hops ~1 stud when squeezed out. | §11.11 |
| Not measured yet, but expected: a lifted puck can pass through the glass. The glass is 0.4 studs thick and a puck at top speed moves 1.67 studs per step. | Geometry |

These are the same two root causes we had with the stick: Roblox's solver lets fast things step through thin things, and client and server don't get identical collision results.

## 3. Options

| Option | Tunneling | Client/server agreement | Rocking, sinking, tumbling | Cost |
|---|---|---|---|---|
| A. Keep Roblox collisions, make boards and glass thick, tune bounce | Mostly fixed | No: bounces still differ per side | Still there | Small |
| **B. Our own puck-vs-rink math in the shared simulation (recommended)** | Fixed at any speed | Yes, by construction | Gone: the puck's height and tilt on the ice are set by our code | Medium |

Option B is the approach that worked for the stick: 0 position corrections on shots since stage A.

## 4. Proposal (option B)

- **What changes:** Roblox no longer collides the puck with the ice, boards or glass. Each 60 Hz step, our code moves the puck against the rink's shape and sets its bounce.
- **What stays with Roblox:** gravity, and the puck against skaters' bodies. Skaters and sticks still collide with the real ice and boards as now.
- **The rink is described by numbers** in `Config`: length, width, corner radius, board height, glass height. The visible rink parts are built to match those numbers.

**How it works:**
- **Ice:** the puck can't go below its resting height. Landing, it bounces by `IceRestitution`; a small enough bounce is dropped so it settles. While it lies on the ice our code holds it flat, and it only spins around its vertical axis. That removes the rocking and the sinking.
- **Boards and glass:** one wall following the rink's outline (straight sides, rounded corners), tested along the puck's whole path in the step, so speed doesn't matter. On contact the puck bounces by `BoardRestitution` and loses some sideways speed by `BoardFriction`. Both are tunable.
- **Height:** the wall has no top (Q17). Boards, glass and everything above them are one wall, so the puck can't leave the rink.
- **Order in a step:** drag, stick contact, then rink contact last, so nothing leaves the step inside a wall.
- **Pinned puck:** stick contact and rink contact are both ours, so a puck squeezed between blade and boards can be handled in one place. The hop gets its own check.

## 5. Stages

Each ends with measured checks, then your playtest.

1. **Stage 1, ice and straight boards:** our math on the current rink shape. Proves no tunneling, client/server agreement on bounces, no rocking or sinking.
2. **Stage 2, rounded corners:** add the corner radius to the math and rebuild the visible rink to match (boards, glass, basic markings).
3. **Stage 3, goals:** goal frames and nets the puck collides with (Q18), sloped like a real goal. Scoring is a later milestone. Built 2026-11-25 (§11).

## 6. Acceptance checks

**Stage 1**
1. **No tunneling:** puck fired at the boards at 25, 60 and 100 studs/s, at angles from 10° to 90°, 20 runs each: stays in every time. Same for a lifted puck against the glass.
2. **Agreement:** the same bounces on client and server at ~120 ms ping: no position or speed corrections on 20 of 20 board bounces at 80+ studs/s.
3. **Bounce:** exit speed and angle match the formula within 5% and 2°.
4. **On the ice:** a gliding puck stays at its resting height (within 0.005), with 0 corrections of any kind in 20 glides and 12 lift landings.
5. **Pinned puck:** pressed into the boards by the blade, it doesn't hop (< 0.05 studs), launch or pass through.
6. **Stick checks unchanged:** the stage A shot series still gives the same result on client and server.
7. **Cost:** added step time reported.

**Stage 2**
8. **Corners:** a puck sent around the boards follows the corner and comes out along the next side, at 30 and 80 studs/s. No sticking, no escape, at 20 start positions.
9. **Visual match:** the puck never visibly sinks into or floats off the boards (gap < 0.05) anywhere on the outline.

**Stage 3**
10. **Goals:** the puck bounces off posts and crossbar, is stopped by the net, and can't pass through the net from behind, at up to 100 studs/s.

## 7. Risks and limitations

- **The rink has to be a shape our math describes.** A rounded rectangle is easy. Anything irregular later (benches, doors) would need more math.
- **The puck is always treated as a flat disc.** It can't roll on its edge or wobble. In the air it can still tumble visually, but collisions ignore that.
- **Puck against skaters stays with Roblox** for now, so body contact can still correct. That belongs with checking (Phase 5).
- **Goal nets** won't deform. The net is a fixed shape that stops the puck and takes most of its speed.
- **Setting the puck's height every step** on the ice could interact with Roblox's own gravity step. It worked for the stick contact's position writes; checked first in stage 1.

## 9. Stage 1 results: ice and straight boards (2026-11-14)

(Placed before the questions so the results sit with the checks.)

**Built:**
- `Simulation/PuckRink.luau` (new): the ice and the wall, called last in `Simulation.step`.
- `Config.Rink` (new): rink size, `BoardRestitution` 0.5, `BoardFriction` 0.1, `IceRestitution` 0.3, `IceBounceMinSpeed` 2, and the rest. `CornerRadius` is 0 until stage 2.
- **In the place, not in a script:** a new collision group `Rink` holds the ice, boards and glass. `Puck` × `Rink` is off. Skaters and blades still collide with the rink; shafts still don't.
- The wall has no top (Q17). The math already takes a corner radius, so stage 2 is mostly the visible rink.

**How it was measured:** Studio play mode, ping ~120 ms, pucks placed and fired by a server script, the client recording every correction. Each server placement shows up as one correction on the client (a teleport can't be predicted); those are excluded below.

| Check | Result |
|---|---|
| 1. No tunneling | ✅ 60 shots at the side boards (20 each at 25, 60 and 100 studs/s, angles 10°–90°): the puck never reached past the wall, on the server or the client's view. 8 lobs at 100 studs/s hitting the wall 7–15 studs up (the glass ends at 12): all stayed in. |
| 2. Agreement | ✅ 0 corrections of any kind on all 60 board bounces and all 8 lobs. Before, bounces at 80+ were corrected by 12 studs/s or more. |
| 3. Bounce | ✅ Exit speed within 0.25% and exit angle within 0.02° of the formula on all 60 (limits were 5% and 2°). |
| 4. On the ice | ✅ 20 glides and 12 lift landings: 0 corrections, no spin, no tilt. Resting height 0.085 at five spots (readings 0.0850–0.0859; see the rounding finding). Landings bounce at 31–33% of the landing speed, once or twice, then settle. |
| 5. Pinned puck | ✅ Blade pressed into a puck on the boards, held, wiggled, then pressed fast: no hop (0.0000 studs), no launch, never past the wall, 0 corrections. The puck is squeezed sideways out from under the blade (0.5 studs along the boards) and the blade ends against the boards. Before: it squirted out at up to 14 studs/s and hopped ~1 stud. |
| 6. Stick checks unchanged | ✅ 10 push shots (flat, open and closed, forehand and backhand): client and server launch velocities equal to two decimals on every shot, lift peaks as in §11.14 of `STICK_DESIGN.md` (0.69 and 2.4 studs), and **0 corrections over the whole flight, landing and board bounce.** Before stage 1, about half the landings had a spin correction and board bounces had speed corrections. This was a 10-shot push series, not the original stage A script. |
| 7. Cost | 0.0007 ms per step resting or gliding, 0.003 ms hitting a wall, 0.009 ms for a double bounce in a corner (edit mode). |

**Findings:**
- **The engine applies gravity in four sub-steps per 60 Hz step.** A falling puck drops 0.625 × gravity × dt² further than its starting speed alone gives. The ice math needs that number (`GravityStepFactor`); with the wrong value the puck rested 0.003 studs high.
- **The position a script reads is rounded, by an amount that depends on where the puck is:** to about 0.00006 studs at (20, 20), 0.0005 at (0, 0), and 0.016 at (10, 10). I don't know why. The motion itself isn't affected (speeds were identical at every spot). `RestTolerance` (0.01) keeps the ice logic from reacting to it.
  - This may also be behind some of the small stick-contact corrections seen earlier (`STICK_DESIGN.md` §12.9). Not tested.
- **A resting puck's vertical speed reads −0.2,** not 0. That's left over from how the puck is held up against gravity and has no effect on play.
- **A puck that settles after a soft landing can sit up to 0.01 studs above the ice.** Not visible, and the stick contact uses the resting height anyway.
- **The client once saw the puck 0.027 studs into the boards for a frame** in 100 runs. Not visible.
- **The pinned puck moves by position only, with zero speed,** so it doesn't slide on once the blade lets go.

**Not done:**
- Puck against skaters with the new ice (still Roblox; not re-measured).
- The puck pinned by a skater's body, or by two sticks.
- The stage 1 feel playtest: bounce liveliness off the boards (`BoardRestitution` 0.5) and off the ice (`IceRestitution` 0.3) are first guesses.

## 10. Stage 2 results: rounded corners and the visible rink (2026-11-16)

**Built:**
- `Config.Rink.CornerRadius` is now 20. `BoardRestitution` went from 0.5 to 0.2 after the stage 1 playtest.
- `Simulation/PuckRink.luau`: a puck sliding along a rounded corner now follows the wall. Before this, the stage 1 math stopped it dead on the curve (found by the first corner test). A slide keeps its speed, less friction from how hard the turn presses the puck into the boards (`BoardFriction`).
- **The visible rink, rebuilt in the place** (`Workspace.Rink`), generated from the `Config.Rink` numbers:
  - `Boards` and `Glass`: four straight runs plus 16 flat segments per corner.
  - `IceSurface`: one rounded sheet, visual only. The old rectangular `Ice` part is kept, invisible, as the floor skaters stand on.
  - `Markings`: center line, center dot, two blue lines (20 from center), two goal lines (11 from each end).
- Styling (textures, logos, board colors) is left for later.

| Check | Result |
|---|---|
| 8. Corners | ✅ Math run: 20 start positions each at 30 and 80 studs/s, leaning 2°–30° into the side boards: 40 of 40 follow the corner and come out exactly along the end boards (0.00° off). 120 shots straight into a corner at 25, 60 and 100 studs/s: none escaped, none stuck. Live run at 124 ms ping, 10 each at 30 and 80: 18 came out along the end boards; the two slowest (30 studs/s, started furthest away) didn't reach the corner exit within the 3 s window. **0 corrections on all 20.** |
| 9. Visual match | ✅ 3,688 probes around the whole outline: the visible board face is never more than 0.012 studs outside or inside the wall the puck uses (limit 0.05). |

**Findings:**
- **A puck rimmed around one corner loses about 15% of its speed** to board friction (80 in, about 57 out in the live run, which also includes ice drag). `BoardFriction` (0.1) tunes this.
- A straight wall bounce still matches the formula exactly, and a puck lying in a corner stays still.
- Cost: 0.0075 ms per step for a corner hit (edit mode).

**Not done:**
- Skaters and sticks against the corner boards (those are Roblox collisions on 16 flat segments per corner; not measured).
- A lifted puck against the corner glass (same wall math as the boards; not run separately).
- The stage 2 feel playtest.

## 11. Stage 3 results: goals (2026-11-25)

**Decided at the start of the session:** a net sloped like a real goal (not a box), built on Opus.

**Built:**
- `Config.Goal`:
  - 6 × 4 opening (inside of the posts, ice to the underside of the bar), posts on the goal line 11 in from each end.
  - Bars 0.2 across.
  - Net top 2 deep, base 3.5 deep, net 0.1 thick.
  - Posts and bar: bounce 0.6, friction 0.1.
  - Net: bounce 0, friction 1.
- `Simulation/PuckGoal.luau` (new), the puck against each goal's 7 convex pieces:
  - posts (vertical bars) and the crossbar (a horizontal bar);
  - the net's top, sloped back and two sides.
  - The puck is measured as the flat disc it is.
  - The step's path is swept so speed doesn't matter. The puck moves only as far as the nearest piece's gap allows, using each piece's rate of approach, which is safe because every piece is convex. Up to 4 contacts per step.
- `PuckRink.step` calls it after the walls and ice, then re-applies the ice rule. The ice rule is now its own function (`iceRule`), with no change in behavior.
- **Visible goals** in `Workspace.Rink.Goals` (`GoalEast`, `GoalWest`), generated from the Config numbers:
  - red posts and crossbar;
  - see-through white net: a top, the sloped back, and sides built from a block plus a wedge;
  - white base tubes on the ice, for looks only (no collision, no queries).
  - Parts are in the `Rink` group, so skaters and sticks hit them and the puck doesn't.

| Check | Result |
|---|---|
| 10. Goals | ✅ **Math run** (edit mode, the engine's gravity step copied):<br>• **Posts:** 60 straight-in shots at 25, 60 and 100 across the whole post: all deflect, 0 penetrations, smallest gap +0.006.<br>• **Crossbar:** 60 lifted shots at ±0.3 around its center: all deflect, 15 drop in, 0 penetrations.<br>• **Into the net:** 60 shots, flat and lifted, at 25/60/100: 60 stay in, settle within 0.8 s, 0 escape through the net.<br>• **From behind, the sides and above:** 90 shots at 25/60/100: 0 get in, 0 penetrations.<br>**Live at 123 ms ping:** 25 shots (10 posts, 5 crossbar, 5 into the net, 5 from behind and the side). Server: posts and bar ring out, all 5 net shots stay in and stop, all outside shots stop against the net. **Client: 0 corrections from goal contact;** the only correction per shot is the server's placement. |

**Findings:**
- At net bounce 0.05, shots at 60 and 100 rolled back out through the mouth within 2.5 s, so the net bounce is now 0. With 0, a hard shot stops dead in the net, and a puck hitting the outside of the net also stops against it.
- Cost: 0.011 ms per step near a goal, 0.001 ms elsewhere (edit mode).
- The net sides treat the puck as its bounding box, so right at a side's edges it can touch about 0.1 studs early. It is exact elsewhere.

**Playtest (2026-11-25):** the size feels "pretty good" (6 × 4 stays) and contact "seems good." The goals **need to look better, with more rounded corners**. That is left for the styling pass, alongside the rink styling.

**Not done:**
- Goal looks: rounded frame corners and a nicer net (playtest feedback above).
- Skaters and sticks against the goal parts (Roblox collisions; not measured).
- The goal can't move and the net doesn't flex (§7).
- Scoring and goal detection are a later milestone.

## 12. Puck handling: light touches went too far (2026-11-25)

**Playtest:** "some slight touches send the puck too far". Skating while handling should be easier and smoother.

**Cause (measured):**
- The puck only slowed by `LinearDrag`, a fixed share (15%) of its speed per second. That barely slows a slow puck: a 3 studs/s touch was still sliding 17 studs away after 10 s.
- A smaller cause: the blade's bounce reached its full 0.2 at only 6 studs/s of closing speed, so normal handling contacts while skating kicked the puck ahead.

**Changed (decided with the user: both):**
- `Config.Puck.IceFriction` = 2 studs/s², a constant slowdown while the puck slides on the ice, applied in `PuckSim` on top of `LinearDrag`. 0 = off.
- `Config.Contact.RestitutionMinSpeed` 2 → 4 and `RestitutionFullSpeed` 6 → 15. Handling touches are dead; hard hits and shots bounce as before.

**Results:** live, 122 ms ping. Old values tested in a separate play session.

| Test | Old | New |
|---|---|---|
| Glide from 2 / 5 / 10 studs/s | 9 / 23 / 46 studs after 8 s, still moving | 0.9 / 5 / 17 studs, stopped |
| Stick nudge forward, aim +0.04 / +0.08 (puck leaves at ~3 / ~7 studs/s) | 17 / 39 studs after 10 s, still moving | 2.2 / 8.5 studs, stopped |
| Stick nudge sideways, aim −0.04 / −0.08 (~4 / ~9 studs/s) | 24 / 50 studs, still moving | 3.7 / 13.9 studs, stopped |
| Skating at ~25, blade catches a slower puck (closing 3 / 6 / 10) | gap up to 0.01 / 0.27 / 0.41 studs, back on the blade after 0.15 / 0.53 / 0.73 s | gap up to 0.00 / 0.05 / 0.06 studs, back after 0.15 s |
| Pass at 30 studs/s, speed after 40 studs | ~24 (math) | 20.7 |
| Shot at 60 studs/s, speed after 40 studs | ~54 (math) | 52.5 |
| Client corrections (6 glides, 8 touches) | — | 0 apart from the test's own placements |

**Trade-off:** passes lose a little more speed over distance (a 30 studs/s pass now stops after ~95 studs). Shots are nearly unchanged.

**Playtest (2026-11-25):** "feels way smoother." Kept as is.

## 13. Bigger rink and RinkBuilder (2026-11-25)

**Request:** "the rink should be slightly larger" (with skating speed lowered slightly at the same time: `MaxSpeed` 25 → 23, `SprintMaxSpeed` 30 → 28).

**Changed:**
- `Config.Rink`: **176 × 77 with 22-stud corners** (+10% from 160 × 70 / 20; this revisits Q16). The look-only numbers that were hard-coded in the one-off stage 2 build are now in `Config.Rink` too: `BoardHeight` 4, `BoardThickness` 2, `GlassHeight` 8, `GlassThickness` 0.4, `CornerSegments` 16, `BlueLineFromCenter` 22 (was 20).
- **`ServerStorage.RinkBuilder` (new dev tool):** rebuilds everything in `Workspace.Rink` from Config: skater floor, rounded ice sheet, boards, glass, markings and both goals. The stage 2 rink and stage 3 goals had been built by one-off scripts that weren't saved. Usage is in the module's header; run it after any change to the rink's size.
- The puck's collision (`PuckRink`, `PuckGoal`) reads the same Config numbers, so it needed no change. Goals are still 11 in from each end (posts at x = ±77). Behind the net there is still 7.5 studs to the end boards.

**Measured:**
- **Visible boards vs the puck's wall:** 1440 rays all around, board face within **+0.026 studs** (check 9 limit 0.05; the small bulge is the flat corner segments on a 22-stud arc).
- **Live:** a puck rimmed around the NE corner never gets more than 0.001 past the wall and comes out along the end boards. A shot at the east goal comes to rest in the net (x 80.1; goal line 77, net back 80.5). The skater spawns as before, and the server reads 176 × 77 and speeds 23/28.

**Playtest (2026-11-25):** "feeling good."

## 8. Questions (answered 2026-11-14)

- ~~Q15.~~ **Decided: option B**, our own puck-vs-rink math.
- ~~Q16.~~ **Decided: 160 × 70 studs with a 20-stud corner radius**, revisited after the first 3v3 playtest.
- ~~Q17.~~ **Decided: the puck always stays in the rink.** No drop at center ice. The boards-and-glass wall in our rink math extends upward with no top. It is not a Roblox part, so it gets the same no-tunneling and client/server agreement as the boards. (This replaces "a puck above that is out of play" in §4.)
- ~~Q18.~~ **Decided: build the physical goals this milestone,** 6 × 4 studs, 11 in from each end. Because the puck is 2× size, the stage 3 playtest should check whether the goal feels too small.
- ~~Q19.~~ **Decided: always flat, no rolling.** The puck still bounces off the ice, boards, glass and goals, and flies when lifted.

## Landing marker (2026-12-22, asked for by the user: like Rocket League's ball marker)

- While the puck is in the air, a solid orange spot on the ice shows where it will first come down, and a ring closes on it as it gets there. Look only (`PuckLanding.client.luau`); everyone sees the same thing. Settings: `Config.PuckLanding`.
- `Simulation.PuckFlight` predicts the landing with the same rules as `PuckRink` and `PuckSim`, including board bounces and the goals. It ignores players, sticks and goalies: a touch moves the marker once it happens. **If the puck's flight or bounce rules change, change them there too.**
- Shows only when the puck gets at least `MinPeak` (1 stud) high. Hidden in goal replays.
- Checked live, predicted vs real first touch: open ice 0.08 studs off, off the side boards 0.14, corner 0.25, hard shot 0.15, into the net 0.00, over the net 0.01. Cost about 0.05 ms per frame, only while the puck is up.
- Test note: at 20 fps a script samples every third physics step, so find the first touch by the vertical speed turning up, not by height.

# Rink and goals: the look

**Status (2026-12-22):** stages 1 (goals), 2 (ice), 3 (boards, glass, ads) and 4a (building, lights) are done and approved. 4b (scoreboards) and 4c (benches, penalty boxes, bleachers, snack bar, banners, wall decor) are done and approved. The rink look is finished. No center-ice logo: it is a neutral community arena.

## 1. Direction
- A small **community rink**, like the reference photo. More rinks may come in later updates.
- Made-up ads and banners, some of them funny. No real brands or teams.
- No water bottle on the net.
- Collisions stay as they are (`Config.Rink`, `Config.Goal`): this is look only. Recommended; the user didn't object when answering the other questions.

## 2. Stages (each one approved before the next)
1. **Goals:** rounded red frame, white padding, center support bar, fine curved net.
2. **Ice and markings:** cleaner white ice, center circle, faceoff circles with hash marks, neutral dots, referee's half circle, smooth crease with a red outline.
3. **Boards and glass:** blue strip along the bottom, line colors up the boards, dark posts between panels, ads.
4. **Building:** walls, beamed ceiling with lights, banners, bleachers, working scoreboard, indoor lighting.

## 3. Stage 1: goal model
`tools/blender/build_goal.py` writes `assets/goal/` (goal.blend, goal.glb, renders). Three meshes: Frame 1,260 tris, Net 8,010, Padding 2,980.

The net is real strands in one opaque mesh. See-through panels flickered and drew in the wrong order (2026-11-29).

**Fit to the collision walls:** the drawn back is 0 to 0.11 outside them (measured at three heights). A puck jammed into a back corner shows 0.11 past the drawn net, at ice level where the padding is. The posts are drawn 0.02 thicker than their collision.

**Net test in Studio** (temporary EditableMesh copies, removed after; still screenshots from about 14 and 42 studs, so shimmer in motion isn't tested yet): strands 0.25 apart and 0.035 wide still read as a net from far away; 0.2 apart (0.028 and 0.04 wide) turned patchy. Picked 0.25 / 0.035.

**In the game:** uploaded as model **96157711403415** ("Breakaway Goal", one upload, no images). The template is `ServerStorage.GoalModel` (colors set by hand, since the importer dropped them; each mesh turned half around, since imported meshes face +Z). `RinkBuilder.buildGoals` puts a copy ("Look") in each goal and makes the collision parts invisible.

**Collision parts:** 16 of 18 are the same as before. The two sloped side pieces of the east goal used to face the other way; they now slope correctly, like the west goal's. Only skaters touch them.

**Live check** (server, bots): shots into the middle, a back corner, up high and the west net stay in; a post shot bounces out; shots at the outside of the net stop there; skaters stop at the side, back and front. No script errors on the client.

## Stage 2: ice and markings

- Built by `RinkBuilder.buildMarkings(cfg)` from plain parts, so the markings needed no upload. Sizes are in `Config.Rink` (NHL sizes scaled to this rink). All of it is look only: no collision.
- The visible ice went from the Ice material (cloudy pattern) to smooth near-white with a slight shine. The invisible ice that skaters stand on is unchanged.
- **Paint** fades a third of the way to the ice's color (`PAINT_FADE = 0.33`), as if under a layer of ice (user's photo reference).
- **Mirrored reflections: slight** (`ICE_SEE_THROUGH = 0.1`; 0.28 was too strong, 0 too plain, 2026-12-22). **Goals only**: the user didn't like the boards reflecting, so the copies of the boards are plain walls in the background color. How they work: Roblox ice can only reflect the sky, so `buildReflection` puts upside-down copies of the boards and goals under slightly see-through ice (`ICE_SEE_THROUGH`). It must be run again after changing boards or goals (`buildGoals` and `build` do it). Players, sticks and the puck are not mirrored.
- **Skate marks:** material variant `RinkIce`, on the ice and the paint. Images drawn by `tools/textures/build_ice.py` into `assets/ice/`, uploaded 2026-12-22 (approved): color 100547553043198, normal 121531231243937, roughness 133011905297241. One tile is 30 studs.
- **Each circle must be one merged part.** Left as about 70 small pieces, circles broke up when seen from the other end of the rink; raising the paint didn't help, merging (plus 0.3-wide lines, was 0.2) did.
- Paint tops sit 0.010 to 0.021 above the ice, in three layers.
- Live check: puck slides over the paint at a constant height and straight; a skater crosses it with 0.001 height change; no client errors.

## Stage 3: boards and glass

- Built by `RinkBuilder.buildBoards(cfg)`. Nothing uploaded: the ads are Studio text with emoji icons.
- `Boards` and `Glass` (what skaters bump into) keep the same shapes; only the glass's color and material changed. `Trim` is look only: yellow bottom strip (0.6 high), blue cap rail, red and blue lines up the boards, dark posts about every 8 studs, ads.
- Ads, picked by the user: Lefty's Dental, Lukewarm Cocoa Co., Third Period Nachos, Your Ad Here. Each shows once per side, with plain white gaps so the puck stays easy to see. Text and colors are in `ADS` at the top of `RinkBuilder`.

## Stage 4: the building

- **4a, `ServerStorage.ArenaBuilder.build(cfg)`** makes `Workspace.Arena`: floor, painted walls (x = +-112, z = +-64), roof at 33, trusses, 36 lamps. Look only: no collision, no shadows. Nothing uploaded.
- **Lighting:** the sun, moved straight overhead (latitude 23.5, clock 12), shines through the shadowless roof as the rink's ceiling light, so players' shadows fall right below them. The puck is too small to show a shadow at any setting tried. The glowing tubes are only for show. Set by `ArenaBuilder.lighting()`.
- Outdoor lighting before this, in case it's needed: Ambient and OutdoorAmbient 70,70,70; Brightness 3; ClockTime 14.5; latitude 0; environment diffuse and specular 1; ShadowSoftness 0.2; Atmosphere density 0.3; Bloom intensity 1; SunRays on.
- The replay camera (z = -52.5, y = 22) is inside the walls and below the trusses (27.5). Keep the space in front of it clear.
- Known: a very high lob (31 studs in a test) passes through the trusses and lamps, since they are look only.
- **4b plan:** a black scoreboard with glowing numbers on each end wall, showing the match's shared score, period and clock.
- **4c plan:** empty metal bleachers, players' and penalty benches, small extras. Banner ideas pitched: Participants 1994; 4th Place (of 4) 2003; Most Improved Parking Lot 2011; Roof Fixed 2008/2009/2012; Lost & Found Champions: 41 Left Gloves.
- **4b as built:** `ArenaBuilder` makes a scoreboard on each end wall (7-segment digits from Frames, no uploads); `ArenaScoreboard.client.luau` runs them from the same `ReplicatedStorage.Match` attributes as `MatchHud`. The scoring team's number blinks during `Goal`. In a shootout the clock is the attempt timer and PERIOD becomes ROUND (not tested live yet).
- **4c layout, picked by the user (real rink layout):** players' benches on the replay camera's side (-Z), one each side of center; penalty boxes with the scorer's table between them on the far side (+Z, by the referee crease), bleachers behind them. Boards and glass stay solid; doors are drawn only. No penalties in the game: the boxes are for looks.
- **Frame rate, 2026-12-22, laptop on battery:** a steady 20 fps with the building, without the scoreboards and without the building at all, so the building is not the cause there. Compare again plugged in, and on a weak device before release.
- **4c as built:** `ServerStorage.ArenaProps.build(cfg)` makes `Workspace.ArenaProps` (about 340 parts, look only). Jokes: penalty box signs "Think about what you did", "Official scorer (best guess)", snack bar menu, lost and found (left gloves only), a bucket on the bleachers with a "Seat taken" sign.
- **Banners** (user: a made-up team with winning years, plus a Home and Away rivalry joke): the Damp Otters, champions 1987, 1988, 1996 ("their bus broke down") and 2009 ("only team that signed up"); "The Great Rivalry" over center ice: Home never lost on the road, Away never won at home. Text is in `TEAM_BANNERS` at the top of `ArenaProps`.
- **Changes the user asked for:** the bleachers are one stand of six rows, front row right at the glass beside the penalty boxes, upper rows behind them. The boxes have solid side walls up to the boards' height with framed windows above. Wall decor by the snack bar: the rink's name (Puddle Creek Community Ice Arena, "mostly frozen since 1974"; `RINK_NAME`, approved by the user), rink rules, a trophy case, employee of the month (the bucket).

## Goal model v2 (2026-12-22, from the playtest: "the puck is covered by the white pads")

- Cause: the padding was drawn up to about 0.3 outside the puck's walls, and the rounded back corners let a puck poke out. Fix in `build_goal.py`: `BULGE` 0.2 to 0.04, `ROUND` 6.5 to 14, padding within the walls' thickness up to a lying puck's height, and a new FIT line that checks it. The puck's collision didn't change.
- Uploaded as model **133283628378196** ("Breakaway Goal v2"); `ServerStorage.GoalModel` uses it. The old one is 96157711403415.
- **The east goal's sloped side pieces were backwards in the running game**, even after the stage 1 fix: `RinkBuilder` gave them a mirrored rotation, which looks right in Edit but gets turned around on loading. Now a proper rotation, checked by rays in a playtest on server and client. Skaters only; the puck uses `PuckGoal`. Lesson: check built collision parts in Play, not only in Edit.

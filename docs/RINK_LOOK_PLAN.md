# Rink and goals: the look

**Status (2026-12-22): stage 1 (goals) done and playtested ("looking great"). Stage 2 (ice and markings) in progress. No center-ice logo: it is a neutral community arena.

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

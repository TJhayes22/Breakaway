# Sound plan

Client-side only: each player's computer watches the puck and skaters and plays the sounds, so game physics never changes. Uses Roblox's AudioPlayer / AudioEmitter objects. Settings in `Config.Sound`. The user picks the audio; picks go in `SoundService.AudioPicks`.

| Stage | Sounds | Status |
|---|---|---|
| 1. Puck | stick, boards, glass, post, net, ice landing, saves | stick, boards, glass and ice built 2026-12-22, post and net added; saves to do |
| 2. Skating and hits | skating loop, hard stops, checks, falls | glide and scrape layers built 2026-12-22, awaiting playtest |
| 3. Match and arena | horn, whistle, buzzer, crowd, hum | horn and buzzer built 2026-12-22, awaiting playtest; whistle, crowd and hum need audio |

Goal (user, 2026-12-22): everything should sound super satisfying. Your own skating stays in the background; others change with speed and distance.

## Skating (`SkateSounds`)

- One recording ("Ice Skate Single Person 3 (SFX)", 9114869118, Creator Store), cut into two looped layers per skater:
  - **Glide** (5.1 to 7.4 s, the calmest part): louder, crisper (low-pass filter) and slightly higher with speed.
  - **Dig** (turns: 3.65 to 4.85 s; stops: 3.1 to 4.4 s, the loudest scrape): follows how hard the edges bite, from sideways slide or braking. Slightly random pitch each time. Turns and carves are softer, deeper and duller, and never reach the sharp cracks at 2.6 to 3.6 s (playtest: "less sharp on our ears"); hard stops stay bright and loud.
- Silent when standing, in the air, knocked down or during a replay.
- Your own plays straight to the speakers; others' come from their position, on an Attachment under Terrain moved every frame. `AudioEmitter.PositionInstance` is documented but not enabled yet (2026-12-22).
- Limits: no separate strides yet (needs single-stride clips); replays have no sound.

## Puck (`PuckSounds`)

- The simulation reports each step's puck velocity before the sticks, after them, and after the boards, ice and goals, plus whose stick touched it (`Simulation.SetPuckHook`, client only, read-only). Hits are therefore exact, and as loud as they were hard.
- Stick: random taps from a stickhandling recording; from 25 studs/s a short crack, a blade smack and a clean low thump join in, over in about 0.2 s. (The first version used the whole crack plus a slowed-down copy: rough, and it rumbled for over a second.)
- Boards, glass (the boards clip, pitched up, until there's a real one) and landing on the ice. The boards clip plays until it has rung out (it was cut at 40% loudness: "cutoff") and is faded faster than recorded, to tuck down a rough rumble in it.
- **Distance:** `PuckSounds` and `HitSounds` work out loudness by distance themselves, at the moment of the hit. Emitters notice a moved point up to ~0.15 s late, so far hits sometimes played near full volume.
- **Others' hits arrive as corrections.** Re-run steps count too, matched by simulation frame so nothing doubles. When a correction brings the puck already hit, a jump in its velocity next to a blade counts as that hit. Bot test: 3 of 4 shots heard before that, 12 of 12 after, about 0.07 s behind the server.
- Posts and crossbar: "Metal Pole Impact With Wrench 7 (SFX)" (9116765275) at 0.57 speed, so the thin pipe (2800 Hz) becomes a bigger one (1600 Hz) that rings longer, with a quiet full-speed tink on top and a reverb tail. The crossbar is a little deeper. Carries across the rink. `PuckRink.step` now returns the goal piece touched; a post wins over the net behind it.
- Net: "Air Swish 1" (106456870308007), slowed down, deeper for hard shots, with a soft low thump from "Body Slam Low End Thump 2 (SFX)" (9113535217) under it.
- To do: goalie saves (bodies are hit through Roblox's own collisions, so not reported here).

## Stick on the ice (`StickSounds`)

- **Scrape:** the skating recording's calm part through a band-pass filter. Follows how fast the blade moves relative to the skater; skating alone barely counts, so it doesn't drone. Only while the blade's lowest corner is on the ice.
- **Knock:** "Hockey Stick Single Hits On Ice Taps 7 (SFX)" (9114814913) when the blade comes down, as loud and bright as it fell fast: lowered, softened, most of its echo cut, with a deep "tock" under it (the same clip at 0.47 speed, lows only). Picking it up plays only the clip's small second bounce, quietly.
- Blade speed is measured from its position each frame: another player's blade reads velocity 0 on this screen.
- The scrape has no clip of its own yet; a real stick-on-ice scrape could replace the filtered one.
- To do: stick on stick, boards and posts.

## Match (`MatchSounds`)

- **Horn:** "Goal horn" (134429090011410) on every goal, shootout goals included; fades as the replay starts.
- **Buzzer:** "Stadium Buzzer 2 (SFX)" (9119561249) when a period runs out.
- Straight to the speakers with an arena echo, so it's the same everywhere on the rink.

## Bodies (`HitSounds`)

- **Check:** a knockdown (`DownFrames`): "Body Slam Low End Thump 2 (SFX)" (9113535217), plus a little of "body_slam01" (106990816709696, very loud and compressed) the harder it was. One thud for a head-on. A softer thump when the body lands.
- **Groan:** "Grunt Ouch" (72066124844939) on 3 of 4 knockdowns; each skater's name gives them their own pitch.
- **Bumps and boards:** spotted by speed suddenly lost next to another body or the boards. Boards add the puck's boards clip, slowed down, as a rattle.
- Goalies make no thud of their own, but skating into one does.

## Clips set aside for the next sounds

- Stick on stick: "Wood Chopping Exterior Single Hits 12 (SFX)" (9120808574).
- Goalie saves: "Body Slam Low End Thump 2 (SFX)" (9113535217), muffled.
- Still missing: whistle, crowd, building hum.

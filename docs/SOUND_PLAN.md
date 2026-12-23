# Sound plan

Client-side only: each player's computer watches the puck and skaters and plays the sounds, so game physics never changes. Uses Roblox's AudioPlayer / AudioEmitter objects. Settings in `Config.Sound`. The user picks the audio; picks go in `SoundService.AudioPicks`.

| Stage | Sounds | Status |
|---|---|---|
| 1. Puck | stick, boards, glass, post, net, ice landing, saves | needs audio |
| 2. Skating and hits | skating loop, hard stops, checks, falls | glide and scrape layers built 2026-12-22, awaiting playtest |
| 3. Match and arena | horn, whistle, buzzer, crowd, hum | needs audio |

Goal (user, 2026-12-22): everything should sound super satisfying. Your own skating stays in the background; others change with speed and distance.

## Skating (`SkateSounds`)

- One recording ("Ice Skate Single Person 3 (SFX)", 9114869118, Creator Store), cut into two looped layers per skater:
  - **Glide** (5.1 to 7.4 s, the calmest part): louder, crisper (low-pass filter) and slightly higher with speed.
  - **Dig** (turns: 3.65 to 4.85 s; stops: 3.1 to 4.4 s, the loudest scrape): follows how hard the edges bite, from sideways slide or braking. Slightly random pitch each time. Turns and carves are softer, deeper and duller, and never reach the sharp cracks at 2.6 to 3.6 s (playtest: "less sharp on our ears"); hard stops stay bright and loud.
- Silent when standing, in the air, knocked down or during a replay.
- Your own plays straight to the speakers; others' come from their position, on an Attachment under Terrain moved every frame. `AudioEmitter.PositionInstance` is documented but not enabled yet (2026-12-22).
- Limits: no separate strides yet (needs single-stride clips); replays have no sound.

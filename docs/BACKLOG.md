# Backlog

Ideas and small features agreed for later, not scheduled yet. Each one still needs a plan before it's built.

## Network
- **Unstable-connection icon** (added 2026-11-28). A small icon on screen when your connection is struggling, like many online games have, so players blame their wifi and not the game.
  - Signal: our own input delivery already counts the frames the server had to guess (`Miss_<UserId>`, MATCH_PLAN.md §24). Rollbacks per second (NetStats) could be a second signal.
  - To decide: the thresholds, where it sits on the HUD, and whether other players see it on your skater.
  - Background: the live lag in MATCH_PLAN.md §24 turned out to be bad wifi (§24.5).

## Puck
- **Fast puck along the boards mispredicts at the end of the rink** (added 2026-12-21, found while testing the chip). A puck fired along the boards at 83 studs/s, with no stick involved, got 13 client corrections up to 7 studs when it reached the end boards and corner (network simulator 55 ms). Slower pucks (25 studs/s) and the same puck with a little lift got 0. Pre-existing, not caused by stage 2. Look at how PuckRink handles the corner at high speed on client vs server.
- **Puck tumbling in the air** (added 2026-12-21). In Puck the puck rotates freely in the air; ours always stays a flat disc (`PuckRink` keeps it level, RINK_PUCK_PLAN.md Q19).
  - Real tumbling is a big job: puck-vs-ice, boards, goals and the stick would all need a tilted cylinder instead of a flat disc, plus landing on an edge, and it adds prediction risk (a puck tumbling off the boards at 80+ already mispredicts).
  - Cheaper first step to consider: tumble only the drawn puck (`PuckVisuals`) while it's in the air, physics stays flat.

## Noted in other docs
- Settings sliders for FOV and sensitivity, with the lobby/settings UI (SKATER_CAMERA_PLAN.md).
- Key rebinding menu (PUCK_GAMEPLAY_RESEARCH.md).
- Rink styling: textures, logos, board colors (RINK_PUCK_PLAN.md).

## Looks
- **First-person gloves** (added 2026-11-29). Your gloves on the stick in first person, maybe with lettering for style. For now first person shows only the stick (SKATER_LOOK_PLAN.md Q77).
- **Arms on other players** (added 2026-11-29). For now bodies have no arms and sticks float in front of them.
- Goalie mispredicts a little after bot test resets (2026-12-21): Goalie_Home's Root gets small corrections (up to 0.03 studs, 0.2 rad turn) 1–2 s after TestReset/TestPuck plus a fast stick move, with the stage 4 cover on or off. Probably the goalie reacting to a teleported puck; check with a real player before chasing it.

## Customization
- **Goal songs** (added 2026-12-22, user's idea). Each player picks a song that plays during the replay when they score; some earned, some for Robux. For now there's one default song for everyone (SOUND_PLAN.md).
  - How: the choice saves in PlayerProfile like the jersey; the server checks ownership and publishes the scorer's song with the goal. Own goals use the default. Add a music on/off setting.
  - Music rights: Roblox's terms bar charging users to listen to a specific track of Licensed Music, or building a music library in a game (seen in the Korean terms and quoted on the DevForum; check the current US terms first). So paid songs must be music we own or have the rights to sell.
  - To decide: the scorer's song (recommended) or one per team. Custom goal horns could work the same way.

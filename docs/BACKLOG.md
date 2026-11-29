# Backlog

Ideas and small features agreed for later, not scheduled yet. Each one still needs a plan before it's built.

## Network
- **Unstable-connection icon** (added 2026-11-28). A small icon on screen when your connection is struggling, like many online games have, so players blame their wifi and not the game.
  - Signal: our own input delivery already counts the frames the server had to guess (`Miss_<UserId>`, MATCH_PLAN.md §24). Rollbacks per second (NetStats) could be a second signal.
  - To decide: the thresholds, where it sits on the HUD, and whether other players see it on your skater.
  - Background: the live lag in MATCH_PLAN.md §24 turned out to be bad wifi (§24.5).

## Noted in other docs
- Settings sliders for FOV and sensitivity, with the lobby/settings UI (SKATER_CAMERA_PLAN.md).
- Key rebinding menu (PUCK_GAMEPLAY_RESEARCH.md).
- Rink styling: textures, logos, board colors (RINK_PUCK_PLAN.md).

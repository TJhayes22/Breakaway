# UI plan: white, blue and red

The user's picks (2026-12-24): the "cyber" look from the first mockups, white panels, the Classic
blue and red, and a goal message that leaves the net in view.

## 1. The look
- Panels are white with two cut corners and a blue edge; main buttons lean; small slanted ticks
  as the only decoration.
- Blue `#1238B0`: the main button, and Home. Red `#B80F2A`: Away, and things that want attention.
  Nothing else is red. Glowing text uses brighter versions, because light needs it.
- Rarity colors stay as they are.
- Over the ice: ink or team-colored plates, since white disappears against ice. The buttons in
  the top right corner are white because the wall is behind them.
- Titles in Michroma, the rest in Titillium Web. (Sarpanch is out: its D looks like an O.)
- No glitching or scan lines so far. If we want some, only on big moments such as opening a pack.

## 2. How it's built
`Kit` (StarterPlayerScripts) has the colors, fonts, shapes, buttons, windows and glowing text.
Shapes are drawn with frames and gradients, so there are no images to upload. Every
screen uses it; the old dark kit (`Ui`) is gone.

Kit draws a button's words on a label of its own, because Roblox draws a button's children over
its own text. Set `Text` and `TextColor3` on the button as usual.

## 3. Steps
1. **Done:** Kit, the lobby (level tag, DAILY, PACKS, PLAY, CUSTOMIZE, CONTROLS, countdown), the
   Play window and the practice area's question.
2. **Done:** the match screen.
   - Goal: only "NAME SCORED!" in light, high up. Assists and XP are small, under it.
   - Score, clock and Tab stats.
   - Sprint: one solid bar, no words, hidden while it's full.
   - Top right: LOBBY (L) and, with a mouse, MOUSE (M), which frees the mouse while you play. The
     stick stays where it is and you can still skate.
   - After the match: the rewards card. On phones it covers the "Final" line, which the score
     at the top already shows.
   - No position label: tried bottom left, and the user took it out.
3. **Done:** Customize, Daily, Packs.
4. **Done:** switch server, pick your spot, controls, tutorial, practice rink bar, travel screen.
5. Done 2026-12-24: motion and sounds for the menus, with the player list, stats page, top icons and
   settings (STATS_PLAN.md).

The player cards keep their own look (rounded, no Kit shapes): they're items, not menus.

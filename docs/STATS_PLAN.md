# Top icons, player list and My Stats: plan

Status: **built and tested in Studio 2026-12-24.** From the user's three reference screenshots. The
user's answers: overall from recent form; settings now, with key bindings; everyone can open everyone's
stats. Not tested yet: a real match with several people, and saving on a published server.

## 1. Saved stats (first, because history starts the day it ships)
Today only XP is saved. Goals and assists live for one match; shots, steals, hits, dekes and
carrying are only counted for the daily tasks. So everyone starts at zero.
- Totals saved in PlayerProfile: matches, wins, goals, assists, shots on target, steals,
  knockdowns, dekes (carried past an opponent), time with the puck, time played, minutes per
  position, stars of the match, last 15 match ratings.
- New to count: completed passes (PuckWatch: a teammate really gets the puck you had).
- Not possible or not worth it yet: saves (the goalies are AI), pass and shot accuracy (they need
  misses to be detected reliably).
- Only real matches count, by the same rules as the match reward (time on the ice, moving).

## 2. Rating and overall
- Match rating 1-10: starts at 6.0. Goals, assists, shots, steals, dekes, passes and knockdowns
  add to it, each with a limit; winning adds a bit, losing takes a bit off. Defenders gain more from
  steals and knockdowns, centers more from goals.
- Overall (OVR) 40-99: the average of the last 15 ratings x 10 (7.4 = 74).
  "-" until 3 matches are played.
- Leaving early keeps the totals but gives no rating.
- Badge colors: bronze under 70, silver 70-79, gold 80-89, ice blue 90+.
- Only for show. It never changes how you skate or shoot. All numbers in Config, to tune later.

## 3. Player list (replaces Roblox's)
- Top right: HOME (blue), AWAY (red), IN LOBBY. Each row: the head of their hockey player, name,
  ping (green, orange, red), G, OVR.
- Lobby: shown, Tab folds it away. On the ice: only while Tab is held (STATS button on touch); it
  takes the place of today's board in the middle and also shows assists.
- The server measures ping and shares it every few seconds; a client can only see its own.
- What we lose: clicking a name for friend/block/report. That stays in Roblox's own menu.

## 4. My Stats
- Left: your own player card (the one you picked, with your hockey player) plus OVR, main position,
  share of matches won, times star of the match.
- Middle: playstyle hexagon, 0-99: Scoring, Playmaking, Shooting, Puck control, Defense, Winning.
- Right: attack and defense numbers. Bottom: bars of the last 15 match ratings.
- Clicking someone in the player list opens the same page for them.

## 5. Top icons
- Roblox has no way to add buttons to its bar. It does say which space beside its buttons is free
  (GuiService.TopbarInset), so ours are our own dark circles that line up with it, also when the mic
  or chat button is missing.
- Settings, Stats, Controls. Drawn with frames, nothing to upload. Shop and emotes get one when
  they exist.
- MY STATS took CONTROLS' place at the bottom of the lobby.
- On the ice the mouse is locked, so press M first. On phones they only show in the lobby: the
  score needs that room.

## 6. Settings
- Effects volume, goal song volume, stick speed, field of view (70-110), and all 19 keys.
- Click a key, press the new one. If another action had it, the two trade, so nothing is ever left
  without a key. Mouse buttons work too. Escape, / and the F keys are Roblox's or for testing.
- Every key shown on screen (HUD, Controls, practice bar, tutorial) follows the binding.
- `SettingsList` (shared) holds defaults and limits, `Settings` (client) is what everything asks,
  `SettingsServer` checks and saves. Only differences from the defaults are saved. It reaches the client as a
  StringValue: attributes here refuse text over 50 characters.
- Sound: everything goes through `SoundLevels`. The game's 3D sounds have their own listener, so
  turning effects down doesn't turn voice chat down.

## 7. Motion and sounds (UI_PLAN.md step 5)
- Windows slide in from the right. Buttons ease to their hover color and grow a line underneath.
- `MenuSounds`: stick taps for hover and click, the net's swish for windows opening and closing.

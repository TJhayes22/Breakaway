# Mobile controls plan

Status: **stages 1 and 3 built 2026-12-25.** User on an iPhone 14 Pro: "feels pretty good", runs smoothly; no tuning yet. Goal: one really good default layout. Letting players move the buttons comes after it feels right.

## 1. What helps us already

- The view follows the skater's heading, so nobody needs a thumb for the camera. Left thumb skates, right thumb is the stick.
- The simulation takes a stick position (`StickAim`), a blade angle (`BladeAngle`) and a move direction (`Move`). It doesn't care where they come from, so touch needs **no physics or server change**, and the server's limits (blade speed, turn rate) are the same for everyone.
- Move is already analog: half a push turns or accelerates half as hard.
- Menus and HUD already scale down for phones. LOBBY and STATS have buttons.

What's missing: every skating and stick input. On a phone today you can go on the ice but not play.

## 2. The layout

```
+----------------------------------------------------------------+
| [roblox]            HOME 2 | P2 1:34 | 1 AWAY    [STATS][LOBBY] |
|                                                                |
|  BLADE                                                 (WATCH) |
|   |=|                                                          |
|   |o|                        (your view)                       |
|   |=|                                                  (JUMP)  |
|                                                                |
|      ( joystick )                               (STOP)         |
|     past its edge: sprint                             (CARVE)  |
+----------------------------------------------------------------+
   left part: skating          rest of the right side: the stick
```

### Skating: left thumb
- The joystick appears where the thumb lands, so you never have to look for it.
- Up/down = W/S, left/right = A/D (turn).
- A diagonal push gives about 70% thrust and 70% turn, exactly like W+D on the keyboard (checked in stage 1; the first version of this plan had it wrong).
- Pushing past the joystick's edge sprints (forward or back, not in a pure turn); it ends when the thumb comes back in.
- Small sideways wobble while pushing forward is ignored, so skating straight is easy.

### Stick: right thumb
- Drag anywhere on the right that isn't a button. The stick moves **with** the thumb, like a mouse or trackpad, and stays put when you lift.
- Left to right across the whole reach is about 2.5 cm of thumb travel (first guess, to be tuned). It has its own sensitivity setting.
- A flick is only a fast drag. There's no shoot button and no swipe detection: the blade hits the puck as it does with a mouse.
- Why not a second joystick that springs back to the middle: the stick would leave the puck every time you lift your thumb.

### Buttons: hold and drag
The problem: the right thumb is on the stick, so pressing Carve or Stop would normally mean letting go of it.
- So **a press that starts on CARVE or STOP holds that button, and dragging on from it also moves the stick.** Mobile shooters do the same with their fire button.
- JUMP: a tap. WATCH: tap on, tap off (it turns the view onto the puck).

### Blade angle: slider, left side
- A small upright slider with the same 9 steps as the scroll wheel. It stays where you leave it; a double tap makes the blade flat. Up is marked LIFT: it opens the forehand, like scrolling down.
- On the left because letting go of the joystick costs little: you glide, losing about 1 stud/s each second. The right thumb keeps the puck meanwhile.

### Left out of the default
- Free look (right mouse).
- Practice: "New puck" becomes tappable. The other three already are.

## 3. How it's built

- `TouchControls` (new client script): draws the controls and tracks each finger from touch down to lift, so two thumbs never mix up. Shown only on the ice, when `UserInputService.PreferredInput` is Touch, and hidden when a menu is open.
- New Scriptable InputBindings beside the keyboard ones on Move, Sprint, Carve, Jump and HardStop, fired inside the simulation step as the mouse aim already is.
- `StickInputController` keeps owning the aim and blade angle; touch feeds it.
- All sizes, positions and sensitivities go in `Config.Touch`, so the later layout editor only has to change those.
- Roblox's own joystick stays in the lobby and must not show on the ice.
- Landscape only.

## 4. Stages

1. **Playable:** joystick, stick, buttons, slider, landscape. You try it on your phone.
2. **Feel:** tune sensitivity, sizes and positions over a few phone rounds. Decide here whether lifting the puck or receiving passes needs any help.
3. **Around it:** tutorial texts and the CONTROLS screen for touch, stick sensitivity in Settings, "New puck" tap, notches and small phones, tablets.
4. **Later:** players move and resize the buttons themselves, saved with their settings.

## 5. Risks

- **Feel can't be judged in Studio.** I can check that inputs arrive, layouts and several screen sizes. Two real thumbs need a real phone, and that needs a published version for each round.
- **Frame rate on phones is unknown.** Every phone also simulates all skaters and re-simulates after corrections. Look at it in stage 1, before tuning feel: a low frame rate would make any layout feel bad.
- **Thumbs cover the screen.** The puck sits low in the view. We may need a slightly different camera angle on phones.
- **Mouse players will probably stay more precise.** Same physics and limits for everyone; no aim help planned unless stage 2 shows it's needed.
- **To check first in stage 1:** that a Scriptable binding at rest doesn't block the keyboard one on the same action.

## 6. Answers (2026-12-25)

- **M1:** sprint by pushing past the joystick's edge.
- **M2:** slider on the left first. The user expects it to be hard to use both; to be tested.
- **M3:** landscape only.
- **M4:** iPhone 14 Pro, on a published version.

## 7. Stage 1 results

Built: `TouchControls`, `Config.Touch`, a Scriptable binding "Touch" on Move, Sprint, Carve, Jump, HardStop and ResetPuck, landscape only, "New puck" tappable.

Checked in Studio on a simulated iPhone 16 (same screen size as the 14 Pro), one finger at a time: joystick, sprint past the edge, stick drag, Carve and Stop held while dragging, Jump, slider, Watch, New puck, a menu opening mid-push, back to the lobby. Layout also on iPhone 7 and iPad. Keyboard and mouse unchanged.

Not checked: two thumbs at once, feel, frame rate, a real device.

### Stage 3 (same day)

- Tutorial: every step has its own words for thumbs, and a SKIP STEP button where PC has N.
- PUCK button beside WATCH: warm-up, practice and tutorial; gone during a match.
- CONTROLS shows the thumbs instead of keys. Its button leads to the stick speed setting, which works for thumbs too.
- Practice buttons without key names.

Checked on a simulated iPhone: the looks, the PUCK tap, and PC still showing its keys. Not checked: playing the tutorial through on a phone, and tapping SKIP STEP in a real one.

### After the phone test (same day)

The round buttons at the top left (settings, stats, controls) are 36 points instead of 44, on every device, and stay on the ice on phones too. The new `TopRow` seats the score, practice buttons and tutorial box between them and LOBBY, or just below when there's no room (small phones; the tutorial on every phone). Practice buttons are 2 x 2 on phones. The player list button moved from beside the score to under LOBBY and is called PLAYERS.

## 8. Sprint and speed (all players, 2026-12-25)

User: sprint is given too much, the bar goes down too slowly, maybe slower base and sprint speed.

| | before | now |
|---|---|---|
| Top speed | 23 | 21 |
| Sprint top speed | 28 | 25.5 |
| Full bar lasts | 4 s | 2.75 s |
| Empty to full | 5 s | 6.5 s |
| Knockdown from (closing speed) | 20 | 18.3 |
| Longest knockdown at | 28 | 25.5 |

The knockdown speeds moved by the same share, so hits need as much of your top speed as before.

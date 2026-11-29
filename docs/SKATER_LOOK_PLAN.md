# Skater look: plan (proposed 2026-11-29, revised the same day after Q74-Q77)

**Goal:** skaters stop being colored boxes. Everyone sees a **floating, stylized player in team colors** (helmet, head, jersey torso; no arms, legs or skates, a bit like a Mii) with their stick floating in front. In first person you see only your stick, as today.

This is **look only**. The physics body, hitboxes, stick and puck don't change, so gameplay, netcode and fairness stay the same. Customization later (faces, helmets, jerseys; bought, unlocked or default) swaps the pieces of this body.

## 1. Decisions so far

- **Q74: a uniform player for now.** Faces and looks become customizable later (buyable cosmetics, unlocks from playing, defaults). The pieces are built as swappable slots from the start.
- **Q75: hybrid.** My code builds the body and moves it; ForgeGUI generates the mesh pieces. The first step is **one test piece**, to judge style, quality and team coloring before generating the rest.
- **Q76: procedural motion,** driven by the simulation.
- **Q77: first person shows only the stick.** First-person gloves (maybe with lettering) are on the backlog.
- **Other players have no arms for now.** Their sticks float in front of them.

## 2. What exists today

- **The skater is its physics box:** `Root`, 2.2 × 5.6 × 1.4 studs, painted the team color by `MatchServer` (goalies darker).
  - Other skaters' boxes are drawn as they are, not smoothed.
  - Your own is hidden on your screen; the camera is inside it at `EyeHeight` 2.3 above its center, about 5.15 above the ice.
- **The stick** is already drawn this way: its physics pieces are hidden and `StickVisuals` draws a look-only copy every frame, smoothed after corrections.
- **Knockdowns** tip and roll the root (`Checking`).
- **The goal replay** (`ReplayController`) records and replays the drawn stick and puck.

## 3. Proposal

### 3.1 How it's drawn
- **A new client script, `SkaterLooks`,** builds a look-only model for every skater on each screen and moves it every frame with `BulkMoveTo`, like `StickVisuals`.
  - The model doesn't collide, can't be queried or touched, and is never replicated: each screen builds its own from attributes that already exist (Team, Heading, TurnVel, Sprinting, Carving, DownFrames…).
- **It follows the root's drawn pose.**
  - Other skaters get correction smoothing (new: today their boxes snap).
  - Your own body isn't drawn on your screen at all.
- **The root box is hidden on every screen** (`LocalTransparencyModifier`).
- **Pieces are slots:** `Helmet`, `Head` (face), `Torso` (jersey). Each slot holds one MeshPart: generated now, swappable for cosmetics later. Team color is applied by code (§3.3).

### 3.2 Shape and height
- The body floats in the upper part of the physics box: head at about eye height, jersey torso below it. Rough targets:
  - the helmet top at the box top (5.65 above the ice);
  - the torso from ~2.2 to ~4.4 above the ice.
- **The empty space under the body:** the puck hitbox still reaches down to 0.3 above the ice, so a raised puck there would bounce off "air". Two options (Q79):
  - (A) **Recommended:** extend the jersey's hem lower and add a soft round shadow on the ice under each player, so the whole hitbox reads as "the player".
  - (B) Shrink the puck hitbox to the visible body. That's a gameplay change (pucks at shin height would pass through players), and needs its own plan.

### 3.3 ForgeGUI pieces and team colors
- **Pieces to generate:**
  - a helmet (shell plus visor or cage);
  - a head with a simple default face;
  - a jersey torso (rounded, with sleeve stubs, stripes at the hem and on the shoulders).
- **One consistent style brief** for all pieces: stylized, smooth, friendly (Mii-like), simple shapes, not realistic, low detail so it reads at a distance.
- **Team colors:**
  - The plan is to **use each mesh's geometry with no texture** and color it in code: jersey = team color, stripes white, helmet = team color or white. That needs pieces split by color, e.g. jersey body and stripes as separate meshes, or a jersey whose stripes are modeled as raised bands.
  - If a piece needs its texture (the face), it's kept, and recoloring is tested on the test piece: Roblox shows a MeshPart's Color only where its texture is see-through.
- **Delivery:** pieces are made with Roblox Studio's built-in mesh generator (ForgeGUI 3D is locked on the current plan, §8) and kept in the place under `ReplicatedStorage.SkaterParts`.
- **Triangle budget:** under ~5,000 triangles per piece; 8 skaters × 3–4 pieces is small.

### 3.4 Procedural motion
Driven by numbers the simulation already has. All of it moves only the drawn body, never the hitbox.
- **Lean:** forward lean with acceleration and speed, more while sprinting; backward lean when braking or skating backwards.
- **Bank** into turns (more when carving).
- **A gentle float bob** while gliding, faster and smaller at speed; a little dip on jump landings.
- **Hard stop:** the body twists slightly sideways.
- **Knockdown:** the body follows the root as it falls and rolls (already free).
- **Head turn:** later, other players' heads could follow where they look. Not in this plan.

### 3.5 Goalies
- The same floating body with goalie pieces: a mask instead of a helmet, a wider torso. Two **pad shapes** float at the pad hitbox positions, with the **five-hole gap** visible between them, so saves and five-hole goals read correctly.
- The goalie pieces are generated after the skater pieces are approved.

### 3.6 Replays
- The replay records each skater's drawn body pose and plays it back with the stick and puck.

## 4. Stages
1. **Test piece:** generate one helmet with ForgeGUI. Check style, triangle count, how it looks in Studio, and team recoloring. You approve the style before more credits are spent.
2. **Body (code first):** `SkaterLooks` with the slots filled by simple placeholder parts, hidden roots, smoothing, team colors, knockdowns and replays. This proves fit and motion while the meshes are made.
3. **Generate the remaining skater pieces** (head, torso, stripes) in the approved style, swap them in, and playtest.
4. **Procedural motion** (§3.4), then playtest.
5. **Goalie pieces** and stance, then playtest.

## 5. Checks
1. **Gameplay identical:** no gameplay code or Config number changes (a new `Config.Look` only). A scripted skating-and-shot run gives the same numbers before and after.
2. **Fit:** the body stays inside the physics box (±0.3 studs) standing, skating and turning; when knocked down it lies where the box lies.
3. **Cost:** with 8 skaters, look updates cost under 0.5 ms a frame on the client (measured with bots).
4. **Smoothing:** other skaters' bodies no longer snap after corrections (~120 ms test).
5. **Readability:** teams are clearly different at the far end of the rink (screenshots).
6. **Replay:** bodies appear in goal replays.

## 6. Risks
- **Generated style may not match between pieces.** Hence the test piece and one shared style brief. The pieces can also be regenerated.
- **Team recoloring of generated textures may not work.** Hence the plan to use geometry only for team-colored pieces.
- **The hitbox below the floating body** (§3.2, Q79).
- **ForgeGUI publishing** puts assets on your Roblox account. Model moderation can take a moment before an asset is usable.

## 7. Questions
- **Q79.** The space under the floating body: (A) longer jersey hem + ice shadow (recommended), or (B) a separate plan to shrink the puck hitbox?
- **Q80.** Helmet style for the test piece: a visor or a cage? Team colored or white? **ANSWERED: visor, team-colored shell.**
- **Q79: ANSWERED (default):** flat pucks already slide under players (hitbox from 0.3 up). Only lifted pucks at about 0.3–2 studs hit the space under the body. Going with (A), a longer jersey + ice shadow, unless you'd rather raise the hitbox (its own plan).

## 8. Stage 1 result: test helmet (2026-11-29)
- **ForgeGUI 3D generation is locked on the current ForgeGUI plan** ("paid_generation_required"). Nothing was charged or published.
- **Used Roblox Studio's own AI mesh generator instead** (MCP `generate_mesh`, Roblox's built-in generation; no ForgeGUI credits). It inserted straight into the place, and with `segmentation = explicit` it split the helmet into named parts: **shell** (1.07 × 1.40 × 1.32 studs) and **visor**, under 4,000 triangles.
- **Team coloring works:** clearing the shell's texture and setting Color gives a clean team-colored shell; the visor becomes see-through gray glass. So pieces are generated split by color, and code colors them (no per-team meshes).
- **Style:** cleaner than expected, but more realistic than Mii-like (vents, ridges, a chin strap). A stronger prompt (toy-like, smooth, no vents or straps) should get closer.
- Both test helmets are at center ice in Workspace (`TestHelmet_Textured`, `TestHelmet_Recolored`), not saved anywhere else yet. They get removed or moved into `ReplicatedStorage.SkaterParts` once you pick the style.

## 9. Stages 2–3 results: body built (2026-11-29)
**You kept the test helmet's style.** Generated with Studio's mesh generator, split by color:
- a **head** (textured face; it came out turned 45° and was rotated to face −Z);
- a **torso**: jersey, collar, pants, plus a "stripes" piece.
- The "stripes" piece turned out to be a white outer shell over the whole jersey, so it was dropped; stripes can come back later as a recolorable band.
- Studio's generator publishes each generation as an asset on your account (head 134441130491904, torso 138522471207439).

**Template:** `ReplicatedStorage.SkaterParts.Skater` (place file only; not in /scripts).
- Its invisible `Origin` stands at the Root's center, front −Z.
- Pieces, each with a `Paint` and a `Slot` attribute:

| Piece | Paint | Slot |
|---|---|---|
| HelmetShell | Team | Helmet |
| HelmetVisor | Glass | Helmet |
| Head | Texture | Face |
| Jersey | Team | Jersey |
| Collar | White | Jersey |
| Pants | Dark | Pants |

- Heights above the ice: helmet top 5.65 (the box top), pants bottom ~1.5.

**Code:**
- **`StarterPlayerScripts/SkaterLooks` (new):**
  - clones the template for every non-goalie skater;
  - paints it (Team = the Root's color, so team changes recolor it);
  - hides the Root box and moves the pieces onto the Root's smoothed pose every frame (`BulkMoveTo`);
  - adds a contact shadow disc on the ice (Q79 A) and a name tag (others only).
  - Your own body is built but hidden on your screen.
- **`Config.Look`** (new): colors, glass, shadow, name tag, smoothing limit.
- **`ReplayController`:** records the drawn bodies instead of Root boxes (goalies still record their box) and hides them during playback.

**Tests** (Studio, you + bot, ~120 ms):
- **Look:** the bot shows as a red player with its stick, shadow and name tag. Your own body is hidden in first person (all 7 parts). Goalies are unchanged (box visible).
- **Teams:** jersey and helmet take the Root's team color (Home blue, Away red).
- **Replay** (two scripted goals): copies of both bodies played back, yours included. Goalie boxes too, and the live bodies were hidden during playback.
- **Fit:** over 2 s, no piece's bounds poked out of its Root box (0.00 studs).
- No console errors.

**Not done yet:**
- procedural motion (lean, bank, bob: stage 4);
- goalie pieces (stage 5);
- the 8-skater cost measurement (check 3);
- the smoothing measurement at ~120 ms (check 5: other bodies use the same smoother as sticks, but aren't measured);
- knocked-down bodies follow the Root's tumble by construction, but haven't been watched.

## 10. Restyle: simple toy-like body (2026-11-29)
**Your feedback on §9:** too realistic, especially the face. You want a simple style like the references (Puck, Ragdoll Soccer): a floating Mii-like character where everything can be swapped for cosmetics later. **Keep the generated helmet.** Crouch and carve poses get adjusted with the motion stage.

**Built** (our own design; the references only set the level of simplicity):
- Simple rounded shapes (Parts rounded by a `SpecialMesh` sphere) instead of the generated head and torso. **You picked option B, shoulders,** over option A, a single egg.

| Piece | Shape (W × H × D studs) | Paint | Slot |
|---|---|---|---|
| Shoulders | oval 2.15 × 1.25 × 1.35 | Team | Jersey |
| Body | oval 1.75 × 2.1 × 1.3 | Team | Jersey |
| Stripe | thin oval band | White | Jersey |
| Head | oval 0.95 × 1.05 × 0.9 | Skin (`Config.Look.Skin`) | Head |
| EyeLeft / EyeRight | small dark ovals | Dark | Face |
| Mouth | small dark oval | Dark | Face |
| HelmetShell / HelmetVisor | generated, kept | Team / Glass | Helmet |

- Removed from the template: the generated Head, Jersey, Collar and Pants.
- **`SkaterLooks`:** "Skin" paint; the name tag sits on the `Head` slot.
- **`ReplayController`:** replay copies keep `SpecialMesh` children (without them the rounded pieces would replay as blocks).
- **Still to split:** the helmet's chin strap is part of the shell, so it can't be colored separately yet.

**Tests** (Studio, you + bot, ~120 ms):
- The bot shows the new look in team red, with its name tag and shadow. Your own body is hidden on your screen (10 parts).
- Fit: no piece's bounds outside the Root box over 2 s (0.00 studs).
- A scripted goal's replay played both bodies with their rounded shapes.
- No console errors.

# Stick look: a good-looking stick that can take skins (plan, 2026-11-25)

**Goal:** the stick looks like a real modern hockey stick, and its looks can be swapped later (skins, blade tape, grip tape) without ever changing how it plays. Stickhandling, passing and shooting are left alone: they already feel good.

## 1. What exists today

- Three **physical** parts, built by `PlayerSetup`, moved by `StickSim`, and collided with by our contact math:
  - `Blade`: a 1.1 × 0.3 × 0.12 box, dark grey.
  - `Shaft`: 0.12 thick, 4.4 long, red.
  - `Handle`: 0.15 thick, 3.5 long, dark grey.
- The shaft and handle **telescope**: they overlap more as the blade comes in (STICK_DESIGN.md §10.4).
- All three are plain SmoothPlastic boxes. That is the whole look.

## 2. The rule this plan keeps

**Nothing physical changes.** The `Blade`, `Shaft` and `Handle` keep their sizes, collision groups, masses and every line of contact math. The puck still hits the real blade and shaft. (A visual-only shaft was rejected on 2026-11-09; this plan does not do that.)

What changes is only **how they're drawn**:
- The three physical parts become invisible (`Transparency = 1`, `LocalTransparencyModifier`) but keep colliding exactly as now.
- A **look layer** draws the stick on top, following the physical parts every frame.

## 3. Proposal

### 3.1 The look layer (client only)

- A new client script, `StickVisuals`, builds a look model for **every** stick in the game (yours and other players') and moves it onto the physical parts each frame (`RenderStepped`).
- **It is never welded or attached to the physical parts and has no physics** (no collision, no queries, no mass). It can't affect collisions, prediction or the server in any way. It exists only on each player's screen.
- Each skater's model carries a **cosmetic id** as an attribute (for now a default). Every client draws that skin, so other players will see your skin once the shop/locker exists.

### 3.2 The pieces, sized to the physics

| Look piece | Follows | Shape | Skin slots |
|---|---|---|---|
| **Blade** | `Blade` | Flat blade the size of the physical box, with a rounded toe and a slightly thicker heel | blade color/finish |
| **Blade tape** | `Blade` | A wrap around the middle of the blade, a hair larger than the blade | tape color + pattern |
| **Hosel** | `Blade` | The short tapered neck where the blade meets the shaft | (shaft color) |
| **Lower shaft** | `Shaft` | Same length and thickness as `Shaft`, slightly rounded corners | shaft color/finish + graphic |
| **Upper shaft** | `Handle` | Same as `Handle` | shaft color/finish |
| **Grip tape** | `Handle` | A wrap along the top of the handle | grip color |
| **Knob** | `Handle` | The taped bulge at the butt end | grip color |

- **Telescoping:** each look piece rides its own physical piece, so the look telescopes exactly the way the physics does.
- **Blade shape (see Q29):** the drawn blade must not differ from the physical box where the puck touches it, or contact will look wrong. So it stays flat (no visible curve), and only the toe tip is rounded, a few hundredths of a stud inside the box's corner.

### 3.3 Skins as data

- A new `ReplicatedStorage.StickCosmetics` module holds a list of skins: shaft color/finish, blade color, tape color and pattern, grip color, and an optional graphic or decal on the shaft.
- A skin is a **look-only** table: by construction it has no field that can change size, mass, reach or speed. That keeps CLAUDE.md's rule that cosmetics never give an advantage.
- **Skins that ship now:** one default (Q28), plus 2–3 examples to prove that swapping works. The shop and locker are later (Phase 7).

### 3.4 How it's modeled (see Q27)

**Recommended: build the pieces from Roblox parts in Studio** (blocks, wedges and cylinders, with materials and textures).
- **Pros:** exact to the physics dimensions, editable and recolorable at runtime, no import pipeline.
- **Cons:** it looks good but not "AAA."

Later, any piece can be replaced by a proper mesh (Blender, or an artist) that fits the same size and attachment points, with no code changes besides the piece's template.

## 4. Stages

1. **Look layer + default skin:** physical parts hidden, the look drawn on top for all sticks, the default skin. Checks 1–4.
2. **Skins:** the `StickCosmetics` data, 2–3 example skins, and a debug key to cycle skins on your own stick for testing. Check 5.

## 5. Acceptance checks

1. **Physics unchanged:** the stage A shot series and the carry and catch-up tests give the same numbers as before (and 0 corrections).
2. **Fits the physics:** every look piece stays within 0.02 studs of its physical part's surface where the puck can touch it (measured across poses, tilts and full telescoping).
3. **No lag or jitter:** the look sits on the physical parts every frame at full blade speed (70 studs/s): no visible trailing (measured offset 0).
4. **Cost:** frame time for 6 sticks reported.
5. **Skins swap live** on all clients without touching the physical parts (their properties are compared before and after).

## 6. Risks and limitations

- **Rendering lag:** client-side parts set each frame are drawn in the same frame, so there is no lag. Checked in 3.
- **Other players' sticks** move with their replicated parts (the look just follows those).
- **Hands, gloves and arms** aren't in this plan; they belong to a later visible rig. The stick will still be held by invisible hands for now.
- **Look quality** from parts is limited; a mesh pass can come later without code changes.

## 7. Questions (answered 2026-11-25)

- ~~Q27.~~ **Parts in Studio.** Every piece at the real dimensions, so any piece can later be swapped for a Blender mesh with no code changes.
- ~~Q28.~~ **Default: a classic wood stick.**
  - Shaft: natural light wood, `Wood` material (not `WoodPlanks`), tan/honey around RGB 205, 170, 125. At most a small dark brand mark.
  - Blade: the same wood, slightly darker so it reads as a separate piece.
  - White blade tape, black grip tape with a knob.
- ~~Q29.~~ **Flat blade** that matches the contact surface exactly.
- ~~Q30.~~ **Slots:** shaft color and finish, shaft graphic, blade color, blade tape color and pattern, grip color, plus **knob color** (separate from the grip). The user mentioned "two more" but listed one; the second is still to come. Every skin also gets an **id** and a **display name** now, ready for a shop or inventory later.

**Fit details decided while building:**
- To stay inside the physical box, only the toe's **top** corner is rounded. That corner sits above a flat puck's height.
- The "thicker heel" from §3.2 is dropped, because it would stick out of the physics.

## 8. Stage 1 results: look layer and the Classic Wood skin (2026-11-25)

**Built:**
- `ReplicatedStorage.StickCosmetics` (new): look-only skin data. Each skin has `id`, `displayName`, `shaft`, optional `graphic`, `blade`, `bladeTape`, `grip` and `knob`.
  - One skin so far: `wood_classic` "Classic Wood".
    - Shaft: Wood material, RGB 205/170/125. Small dark-brown "BREAKAWAY" mark.
    - Blade and neck: Wood material, RGB 170/130/85.
    - White Fabric blade tape, black Fabric grip tape and knob.
  - `StickCosmetics.get(id)` falls back to the default for unknown ids.
- `StarterPlayerScripts/StickVisuals` (new, client only): for every skater's stick it hides the three physical parts on this screen (`LocalTransparencyModifier`) and draws 9 anchored look pieces, moved onto them every frame with `BulkMoveTo`. The pieces don't collide, can't be hit, and aren't welded.
  - Blade: main, toe and toe-round pieces, plus the blade tape.
  - Lower shaft: shaft and hosel, plus the brand mark on both broad sides, 0.85 studs above the heel.
  - Upper shaft: handle, grip tape and knob.
  - A change to `StickSkin` redraws the look.
- `PlayerSetup`: each skater model gets `StickSkin = StickCosmetics.DefaultId`. That is its only change.

**Measured live:**

| Check | Result |
|---|---|
| 1. Physics unchanged | ✅ Physical Blade/Shaft/Handle keep `Transparency` 0, `CanCollide` true and their collision groups; only the on-screen modifier changes. Catch-up test at ~22 studs/s (closing 3/6/10): gap at most 0.06, back on the blade after 0.15–0.17 s, the same as before. 0 corrections apart from the test's puck placements. No simulation code was touched. |
| 2. Fits the physics | ✅ Measured from live positions over 30 frames, how far each piece reaches outside its physical part: blade pieces ≤ 0.002, blade tape 0.010, shaft and handle 0.000, grip tape 0.010, hosel 0.019. **Knob 0.026**: at the butt end, which a puck can't reach. Offsets are fixed to each physical part, so poses, tilt and telescoping don't change this. |
| 3. No lag | ✅ Same-frame offset 0 (the look is placed after physics, at the last render priority). Smoothness at speed is for the playtest. |
| 4. Cost | ✅ 0.014 ms per frame for 6 sticks (54 pieces). |

**Seen in screenshots:** the shaft reads as honey wood; the blade and neck are darker wood; white tape; a rounded toe; black grip and knob; the brand mark sits just above the neck. Only ~1.7 studs of the lower shaft shows below the handle in a normal pose, which is why the mark is measured from the heel.

### 8.1 One solid stick (2026-11-25, after your first look)

**Feedback:** the stick should look like one solid piece. The handle and the tape by the knob "glitch out."

**Causes (measured):**
- The look drew the two telescoping physical pieces separately (lower shaft 0.12 thick, handle 0.15), so a step slid up and down the stick as the reach changed.
- With the stick pulled in, the physical lower shaft reaches **up to 0.90 studs past the butt end** (aim reach 0, every side), so the wood showed through the knob.
- The physical upper piece also wanders up to 0.04 studs off the lower piece's line (the physics drives each piece separately), so tape fixed to it drifted against the wood.

**Changed (look layer only, physics untouched):**
- **One drawn shaft**, re-sized every frame from the heel (lower piece's end) straight to the butt (upper piece's end), 0.13 thick all the way: 0.005 over the physical lower shaft, 0.01 under the handle.
- The **neck, grip tape and knob ride the drawn shaft** (fixed distances from its heel or butt end), so the whole drawn stick is rigid. The brand mark is placed in studs from the heel, so it doesn't slide as the shaft stretches.
- Tape padding 0.01 → **0.015**: part positions are rounded by a few thousandths of a stud per part, which put the old tape within reach of z-fighting.

**Measured (live, same frame):**
- **Smooth mouse sweeps at full blade speed (70 studs/s):** the drawn shaft stays within **0.83° and 0.023 studs** of the physical lower shaft over its bottom 1.5 studs (where a puck can touch it). Settled: 0.31° and 0.010.
- **Script snapping between poses instantly** (not possible with a mouse): up to 27° for a frame.
- **Grip tape and knob vs the drawn shaft:** ~0.003 studs, the position rounding.
- Screenshots: pulled in and side-on, the stick reads as one continuous piece with no step, and nothing shows through the knob.

**Physics finding, not changed:** the physical lower shaft sticking ~0.9 studs past the butt when pulled in is a real collider up by the hands. A puck rarely gets there; trimming it would be a physics change, for a separate decision.

### 8.2 Knob flicker and the second skin (2026-11-25)

**Feedback:** the knob still flickered. As the second "extra," the user asked for a **black stick with white tape** (blade and grip). This is read as a second **skin**; the slot list stays as agreed in Q30.

**Cause:** the knob's outer end, the grip tape's end and the shaft's end all lay in the same plane at the butt, which z-fights. The neck and the shaft shared their end plane at the heel the same way.

**Fix:** the knob and the neck now stick out `END_OVERHANG` (0.015) past the shaft's ends. Measured live: the knob ends 0.018 past the shaft, and the neck 0.016 past the heel. The grip tape and shaft ends (0.0045 apart from rounding) are both hidden inside the knob.

**Second skin:** `black_white` "Black & White": black SmoothPlastic shaft and blade, white "BREAKAWAY" mark, white blade tape, white grip and knob.

**F3 (Studio only):** cycles your stick skin. `DebugOverlay` fires `DevCycleStickSkin`, a RemoteEvent that `DevTestHarness` creates only in Studio. The server sets the skater's `StickSkin`, so all clients redraw. Tested live: `wood_classic` → `black_white`, look rebuilt. (Screenshots of the new skin failed: the capture tool returned a black viewport this time.)

**Playtest (2026-11-25):** "feeling good." Stage 1 is done. From stage 2, the second skin and the F3 cycle key were built early (§8.2); still open: blade-tape patterns, and a third example skin if wanted.


## 9. Phase 2: a realistic stick model (plan, 2026-12-20)

**Your request:** replace the basic stick look with a realistic hockey stick, keeping every piece swappable for skins and cosmetics (tape, stick skin, knob and so on).
- Shaft: a slightly rectangular cross-section with rounded edges, tapering toward the blade, with a grip tape section and an end knob.
- Hosel: the transition from shaft to blade.
- Blade: thin, slightly curved, with a toe and a heel, at Puck-like proportions.
- Matte carbon look with black tape, as a skin.
- **Physics untouched.** Report how far the visual blade is from the 1.1 × 0.3 hitbox; resizing the hitbox is a separate, later step.

**Decided (2026-12-20):**
- The meshes are built by a script in **Blender** (installed 5.3.1), run headless, and uploaded once as mesh assets. You can open the saved `.blend` and tweak by hand.
- **The hosel bends** (changed 2026-12-20 after the first renders: "a hosel isn't typically like that"). Our blade-to-shaft angle changes with reach (about 25° to 80°); a real stick's is fixed. The first draft hid that with a ball-shaped joint. Now the hosel is a real molded neck from the blade's heel up into the shaft, skinned to two bones at the heel point: `BladeBone` follows the blade and `ShaftBone` follows the shaft, with weights blending along the hosel. `StickVisuals` sets `ShaftBone` every frame, so the hosel bends smoothly at any angle (renders at 25°, 45° and 75°: `assets/stick/preview_hosel_bend.png`).
- The new shape is the base that **every skin recolors**. Classic Wood stays the default; a **matte carbon + black tape** skin is added, **with a carbon-weave texture**.
- Phase 1 was committed first (58eb0a9).
- **Superseded:** Q29's flat blade that exactly matched the hitbox (§7). The blade is now curved and at real proportions, and the mismatch is reported instead.

### 9.1 Pieces (one mesh each, one skin slot each)

| Piece | Shape | Skin slot |
|---|---|---|
| `Shaft` | 5.2 heel to butt, fixed (the stick no longer stretches, so the mesh is static). Rounded-rectangle cross-section, about 0.14 × 0.10 at the top, tapering to about 0.11 × 0.08 just above the hosel | `shaft` color + material + optional texture; `graphic` (brand mark) |
| `Hosel` | Molded neck from the blade's heel (about 0.24 tall, a hair thicker than the blade) curving up into the shaft (ending 0.5 up it, over the shaft's taper). Skinned to `BladeBone` / `ShaftBone`, so it bends with the angle | `blade` color (as now) |
| `Blade` | Thin (about 0.04), about 1.1 long, about 0.25 tall at the heel rising to about 0.28 toward a rounded toe, curved about 0.04 deep (cupped on the forehand face) | `blade` color + material + optional texture |
| `BladeTape` | A shell a hair outside the blade over its middle, following the curve | `bladeTape` color + pattern |
| `GripTape` | Sleeve over the top ~1.4 of the shaft | `grip` color |
| `Knob` | Rounded bulge at the butt | `knob` color |

- The dimensions above are starting points. Judge them from the Blender renders before anything is uploaded.
- Each piece gets UVs, so a skin can lay a texture on it: the carbon weave now, tape patterns later.
- **Texture slot:** a skin names a texture template (a `SurfaceAppearance` kept in `ReplicatedStorage`, with its alpha set to overlay so the skin's color shows through the weave). `StickVisuals` clones it onto the piece; scripts can't set `SurfaceAppearance` maps at runtime, so they're prebuilt.

### 9.2 Stages

1. **Blender build script** (in the repo, `tools/blender/build_stick.py`): builds the six pieces at the dimensions above, saves `assets/stick/stick.blend`, exports `assets/stick/stick.glb`, and renders preview images (first-person-like and side views) for you to judge. **Nothing in the game changes.**
2. **Your look review** of the renders; iterate on dimensions in the script.
3. **Upload** (needs your consent and an approved upload folder): 1 model asset (the GLB, six meshes) + 1 image (the carbon weave), following the import checklist (scale, orientation, colors verified). The meshes go into `ReplicatedStorage` as a template.
4. **`StickVisuals` uses the template:** pieces placed on the physical parts as now, skin colors and materials per slot, the graphic on the shaft. Add the **Matte Carbon** skin (`StickCosmetics`).
5. **Checks** and your playtest.

### 9.3 Acceptance checks

1. **Physics unchanged:** no physics file changes. The physical parts' properties are compared before and after, and a short shot series gives the same numbers.
2. **Fit report** (for the hitbox decision): the visual blade's length, height, thickness and curve depth against the 1.1 × 0.3 × 0.12 box, and the gap between the visible face and the face the puck actually touches. The same for the shaft against the physical 0.12 / 0.15 pieces.
3. **One stick:** no gap or kink at the hosel across all reaches, tilts and lifts (the bending hosel, including the scroll tilt's sideways swing).
4. **Skins swap live** (F3) on every piece, including the texture slot.
5. **Cost:** frame time with 6 sticks.

### 9.4 Known trade-offs

- **A realistic blade is much thinner than the hitbox** (about 0.04 vs 0.12). The puck will stop about 0.04 short of the visible blade face on each side until the hitbox is resized. That's the mismatch you asked to see.
- **The physical shaft is 0.12 square (handle 0.15).** A rectangular 0.14 × 0.10 shaft is narrower than the hitbox on its thin side (by 0.01 per side) and wider on the other.
- **Uploaded assets are permanent** on your account (only the Creator Dashboard can archive them). I'll upload only after the look is approved from renders, to avoid re-uploads.

**Risk added with the bending hosel:** it depends on Roblox importing the GLB's skin (the two bones and their weights) as a skinned `MeshPart` with `Bone` children. That gets checked right after the upload. If the bones don't come through, the fallback is a fixed hosel molded at about 45°, which creases visibly at the extremes.

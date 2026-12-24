# Character models and cosmetics: plan (proposed 2026-12-21)

**Goal:** skaters look like **floating Roblox-style characters**, built in Blender:
- jerseys and pants in red vs blue;
- a name and number on the back that each player picks;
- a default helmet with unlockable visor colors and other helmet extras;
- unlockable face styles.

The only animations are a **crouch** and a **jump**. The **knockdown tumble stays** (you like it).

This is **look only**, like today's body (SKATER_LOOK_PLAN.md): the hitbox, the stick and the puck don't change. Cosmetics never change gameplay (CLAUDE.md §5).

## 1. What exists today

- `SkaterLooks` (client) draws a look-only body for every skater from `ReplicatedStorage.SkaterParts.Skater`. Each piece has a `Paint` (Team, White, Dark, Skin, Glass, Texture) and a `Slot` (Helmet, Head, Face, Jersey).
- The pieces: rounded Part ovals for the shoulders, body, stripe, head, eyes and mouth, plus a generated helmet shell and visor (SKATER_LOOK_PLAN.md §10).
- Team color comes from the Root, which `MatchServer` paints. Your own body is hidden on your screen. Replays record the drawn bodies.
- There is no player data yet: no saving, no unlocks, no names. That is the roadmap's Phase 7.

## 2. The reference: how Ragdoll Soccer does cosmetics

From fan wikis and guide sites (not confirmed in game):
- **Team kits belong to the team.** Shop cosmetics change your character's look, not the team kit.
- **Personal cosmetics** are hair, faces, accessories (head and face), emotes and goal celebrations.
- **Coins** (earned, from codes, or bought with Robux) buy everything.
- **Random packs** sell for 49 Robux for one or 199 for five. A **featured stand** in the lobby sells one item of each kind every day, priced by rarity, from 74 Robux for Common up to 599 for Mythic. There are also **bundles** and celebration bundles.

**What we take from it:** the team kit stays readable (red vs blue is never in doubt), and players express themselves through their head: helmet, visor, face. Their packs are paid random items, which come with Roblox rules (§7).

## 3. The character

### 3.1 Style and pieces (Q108)
**My recommendation:** a chunky Roblox-style character.
- A blocky torso with rounded edges (the jersey).
- A hips and pants block below it, floating, with no legs or skates.
- A classic rounded Roblox head under the helmet.
- **Floating gloves** on the stick grip. This needs no arms, it reads instantly as "a player holding a stick", and it fits Roblox.

Every piece stays inside today's hitbox, so what you see is what you hit.

| Slot | Piece | Paint | Customizable |
|---|---|---|---|
| Jersey | torso shell | team color | jersey style later (always in team colors) |
| Jersey | trim (collar, hem and sleeve stripes) | white or team trim color | with the jersey style |
| Jersey | back name and number | text | name and number (§4) |
| Pants | pants block | team pants color | no (team kit) |
| Head | head | skin | skin tone (Q113) |
| Face | face | texture on the head | face styles (§5.2) |
| Helmet | shell | team color | finish later; shapes later |
| Helmet | visor | glass tint | visor color (§5.1) |
| Helmet | trim and chin strap | dark or white | trim color (§5.1) |
| Gloves | two gloves | team color with white cuffs | later |

### 3.2 Team colors (Q109)
- **Blue team:** blue jersey with white trim, navy pants.
- **Red team:** red jersey with white trim, black pants.

This is all in `Config.Look`, so you can tune it. Goalies use the same kit with a mask and pads later (§8, stage 6).

### 3.3 Built in Blender
- A Blender Python script builds every piece, so it can be rebuilt and tweaked. You get the `.blend` to open and adjust by hand, like the stick.
- Pieces are **split by paint**: one mesh per color zone, so code paints them, with no texture per team.
- **Faces are the exception:** each face is an image on the front of the head.
- About 1,000–3,000 triangles per piece, so 8 skaters stay cheap.
- **You see renders before anything goes into Roblox.** Blender renders the character to images on this machine, in both kits and from several angles. You pick the style from those.

### 3.4 Import into Roblox
- The meshes go up as Model assets through Open Cloud, with the Studio import tools.
- **Uploads are permanent assets on your account** and go through moderation. I'll ask before the first one and upload only approved designs.
- Face images go up as Image assets the same way.
- After import I check scale, rotation, colors and fit inside the hitbox, then rebuild `SkaterParts.Skater` with the new pieces and their `Paint`/`Slot` attributes.

## 4. Name and number on the back

- **Number:** 0–99, picked by the player. Two teammates may wear the same number, which keeps it simple (Q110).
- **Name:** a jersey name up to 12 characters, shown in capitals. It defaults to the player's Roblox display name.
  - **Roblox rule:** text that players write and others see must be **filtered on the server** with `TextService`. The server also allows at most one change per player per minute, and saved names are filtered again each time the player joins. If filtering fails, the name doesn't show.
  - That's built in from the start. Without it Roblox can restrict or take down the game.
- **Drawn with** a `SurfaceGui` on a flat panel on the back of the jersey (the torso's back is modeled flatter for this). It uses a bold Roblox font and the team trim color.
  - Others see your back; you see it in the lobby's third-person view.
  - The number can also go on the helmet's sides (Q110).

## 5. Unlockable cosmetics: what to offer

The rule throughout: **cosmetics are seen by others, never by you in a way that helps or hurts.** For example, your own visor tint never tints your screen.

### 5.1 Helmet (the default shape now; more shapes later)
- **Visor tint**, the first unlock set: Clear (default), Smoke, Amber, Ice Blue, Rose, Gold Mirror, Chrome Mirror, Iridescent (shimmers with the view angle; a rare one).
- **Visor shape:** half visor (default), full visor, cage, no visor. This needs extra modeling, so it's a later set.
- **Trim and chin strap color:** a small palette.
- **Helmet stickers:** decals on the sides, such as stars, flames, a flag, or your number.
- **Shell finish:** matte, gloss, metallic. The shell stays in the team color so teams stay readable (Q111).
- **Helmet shapes** (classic, modern, retro): later. The slot system already allows them.

### 5.2 Faces
- **A default face** plus about 6–10 unlockable ones at launch, each a simple bold drawing that reads from across the rink: happy, determined, smirk, tongue out, sunglasses-eyes, sleepy, and so on.
- I draw them in our own style (not copied from Roblox's or other games' faces) and render each to an image.

### 5.3 Rarity
**Uncommon (green), Rare (blue), Epic (purple), Legendary (gold-orange)** (user, 2026-12-23; the lowest was Common). The free starter gear has no rarity. Rarity sets the price and how often an item is featured. It is never a power level.

### 5.4 How you get them (Q112)
**My recommendation:**
1. **Earned:** a reward at each player level (XP from matches), plus coins from matches.
2. **A coin shop with fixed prices,** with a featured item that rotates daily like Ragdoll Soccer's stand.
3. **Robux:** direct purchases of specific items or bundles, and coin packs.
4. **Paid random packs:** not at first.
   - If we add them, Roblox requires checking `PolicyService` for each player, offering restricted players another way, and **showing numeric odds** before every purchase.
   - Packs bought with coins that were bought with Robux count as paid random items too.

The economy itself (XP, coins, levels, shop) is Phase 7. **This plan builds the cosmetic slots, the catalog, and saving what you own and wear**, so the economy plugs in later.

## 6. Crouch and jump

Both are procedural: code moves the drawn pieces, with no Roblox Animator. It's driven by the simulation's state, so everyone sees it the same way and it costs almost nothing.
- **Crouch:** the torso sinks and leans forward, and the head and helmet tuck down. It eases in and out over about 0.1 s.
- **Jump:** a quick squash before takeoff, a stretch going up, a tuck in the air, and a squash on landing.
- **Knockdown:** unchanged. The body follows the Root's tumble.
- **Your own view:** the camera doesn't change. This is only how others see you.

## 7. Saving and sharing your look

- **Saved** in a data store with one key per player, `User_<UserId>`. That's Roblox's recommended form, so a player's data can be deleted automatically on request. It holds:
  - what you own;
  - what you wear: face, visor, trim, stickers, number, jersey name.
- **The server decides what you wear.** You ask to equip an item, and the server checks that you own it. Your look is then shared as attributes on your skater, and every screen draws it from those, like the team color today.
- **Testing in Studio:** data stores need "Enable Studio Access to API Services" in the place's settings. Text filtering doesn't filter in Studio, so the name filter gets a real test only on a live server.
- **Equipping for now:** until the lobby and locker room exist (Phase 6), a small dev-only panel or chat command lets you try looks in Studio.

## 8. Stages (each one playtested before the next)

1. **Style renders:** a Blender script builds the character (torso, pants, head with the default face, helmet shell, visor and trim, gloves). You get renders in both kits, front, back and side, plus the `.blend`. **No uploads.** You approve or adjust the style.
2. **Import and swap in:** upload the approved pieces (with your consent), rebuild the template, and paint the team kits. Check the fit inside the hitbox, the cost with 8 skaters, replays, and that your own body stays hidden.
3. **Gloves on the stick:** the gloves follow the drawn stick grip, for other players only.
4. **Name and number:** the back panel, server filtering with the one-per-minute limit, defaults, shared as attributes.
5. **Crouch and jump motion.**
6. **Cosmetic system:** the catalog (items, slot, rarity), saving what you own and wear, server checks, the dev equip panel. First sets: visor tints, then faces.
7. **Goalies** in the same style (mask, pads with the five-hole gap).

## 9. Risks

- **Uploads are permanent** and moderated. Upload only approved designs, and never re-upload to get around a pending check.
- **The importer** often gets scale, rotation and colors wrong, and that's checked every time (stage 2). Blender's colors are linear and are converted.
- **Text on the back:** a SurfaceGui is flat, so the jersey's back needs a flat-ish area or the text floats. That's designed into the torso.
- **Floating gloves** must follow the stick smoothly, using the same smoothing as the stick, or they'll jitter.
- **Text filtering** can't really be tested in Studio.

## 10. Questions

- **Q108, body style:** blocky Roblox-style torso, floating pants block, rounded Roblox head under the helmet, floating gloves on the stick, no arms, legs or skates? I recommend **yes**. Or did you mean something else by "floating Roblox characters" (for example legs, or arms)?
- **Q109, team kits:** blue/navy and red/black with white trim? I recommend **yes**.
- **Q110, numbers:** 0–99, teammates may share a number, and the number also on the helmet sides? I recommend **yes, yes, yes**.
- **Q111, helmet shell color:** always the team color, with personal style on the visor, trim, stickers and finish? I recommend **yes**, so teams read instantly.
- **Q112, unlock sources:** level rewards, a fixed-price coin shop with a daily featured item, and direct Robux purchases, with no random packs at first? I recommend **yes**.
- **Q113, skin tone:** a free choice from a palette, or one fixed skin color (classic Roblox yellow) for everyone? I recommend **a free palette**.

## Sources

- [Ragdoll Soccer codes (Dexerto)](https://www.dexerto.com/roblox/ragdoll-soccer-codes-3427566/)
- [Roblox Ragdoll Soccer codes (TechWiser)](https://techwiser.com/roblox-ragdoll-soccer-codes/)
- [Ragdoll Soccer wiki: Modes, Clubs and Shop (robloxdatabase.com)](https://robloxdatabase.com/games/ragdoll-soccer/)
- [Ragdoll Soccer wiki (ragdollsoccer-wiki.wiki)](https://ragdollsoccer-wiki.wiki/)
- [Ragdoll Soccer celebrations (ragdoll-soccer.wiki)](https://www.ragdoll-soccer.wiki/cosmetics/ragdoll-soccer-celebrations)
- [Ragdoll Soccer (Bloxodes wiki)](https://bloxodes.com/wiki/ragdoll-soccer)
- [Ragdoll Soccer codes (Destructoid)](https://www.destructoid.com/ragdoll-soccer-codes/)
- Roblox: [text filtering](https://create.roblox.com/docs/ui/text-filtering.md), [paid random items](https://create.roblox.com/docs/production/monetization/paid-random-items.md), [right to be forgotten in data stores](https://create.roblox.com/docs/cloud-services/data-stores/right-to-be-forgotten.md)

## 11. Your answers (2026-12-21)

- **Kits:**
  - **Red team:** red jersey on red pants, with stripes near the bottom of the jersey (your Carolina photo).
  - **Blue team:** a blue jersey with white stripes on blue pants (your Toronto photo).
  - "Blue on white" might mean a white alternate jersey with blue stripes, so stage 1 renders that too.
  - Stripes go near the hem and on the sleeves, in our own layout, with no team logos.
- **Numbers:** on the back of the jersey and on the shoulders, not on the helmet. The name goes above the number on the back.
- **Helmet:** the shell is in the team color for now. The visor and the trim (chin strap and accent color) are customizable.
- **Skin tone:** a free choice.
- **Rewards (a starting point, open to debate):**
  - **Leveling up gives packs, styled like hockey cards.** They're free, so they aren't paid random items.
  - **Daily rewards** are coins.
  - **Robux** buys "good packs" with the odds shown, and specific items directly in the shop.
- **Rules that come with paid packs:**
  - The server checks `PolicyService` for each player before showing or selling a paid pack. Restricted players get a direct-purchase or free path instead.
  - The odds of every outcome are shown as percentages before purchase.
  - **If coins can be bought with Robux, a pack bought with coins also counts as a paid random item.** So either coins are earn-only, or coin packs follow the same rules (Q114).
- **No gloves** (Q108, part answered): the stick floats in front of the player, as today. Stage 3 (gloves) is dropped.
- **Not answered yet (see the stage 1 renders, §12):** the rest of Q108. The stage 1 renders show my recommendation so you can react to it: a blocky jersey with short sleeve caps, a floating pants block, a rounded head, no arms or legs.

**New questions** (answered in §13):
- **Q114:** can coins be bought with Robux? **Yes**, in bundles with the bonus shown.
- **Q115:** what are direct Robux purchases for? **The featured shop's items.** Packs can be bought with coins or Robux, and featured packs can appear in the featured shop.

## 12. Stage 1 result: style renders (2026-12-21)

**Built by** `tools/blender/build_character.py` (run headless, about 30 s). It writes to `assets/character/`:
- `character.blend`: open it to tweak by hand.
- `face_default.png`.
- `render_lineup_front.png`, `render_lineup_back.png`, `render_side_red.png`, `render_back_closeup.png`, `render_head_closeup.png`.
- `render_visor_tints.png`: Clear, Smoke, Amber, Ice Blue, Rose, Emerald, Gold Mirror, Chrome Mirror.

**What's in it:**
- Three kits:
  - red on red, with white, black and white hem stripes;
  - blue with white stripes on blue pants;
  - a white alternate with blue stripes.
- Three skin tones: light, classic Roblox yellow, dark.
- A blocky jersey with short sleeve caps, a floating pants block, the classic rounded head with a simple face.
- A team-colored helmet with an accent stripe and chin strap in the trim color, and a clear half visor.
- The name and number on the back, and the number on both shoulders.
- No gloves: the stick floats in front.

**Pieces** are split by paint: Jersey, Sleeves, HemBand, WideBand, ThinBand, SleeveWide/SleeveThin, Collar, Pants, Head, Face, HelmetShell, HelmetAccent, ChinStrap, Visor. That's about 12,000 triangles per skater, 5,100 of them in the helmet shell, which can be cut down.

**Not like the game yet:**
- The name and numbers use Arial Black here. In game they're drawn by a SurfaceGui in a Roblox font.
- Roblox's glass and metal look different from Blender's, so the visor tints get re-checked in Studio.
- The stick is a simple stand-in.
- Nothing is uploaded.

## 13. The shop and packs (your answers to Q114 and Q115, 2026-12-21)

**How it works:**
- **Coins:**
  - **Earned:** daily rewards (and later, match rewards).
  - **Bought with Robux:** coin bundles show their bonus (for example "+20% bonus"). Prices come later.
- **Packs** (styled like hockey cards):
  - **Free packs** come from leveling up.
  - **Other packs** are bought with coins or directly with Robux.
  - **Featured packs** can appear in the featured shop.
- **Featured shop:** featured items are bought directly with Robux. It rotates and can also hold featured packs.

**What Roblox requires:** coins can be bought with Robux, so **every pack bought with coins or Robux counts as a paid random item**. That holds even when the coins were earned, because they're the same currency. For those packs:
1. **A policy check per player:** before showing or selling a pack, the server asks `PolicyService` (`GetPolicyInfoForPlayerAsync`). If `ArePaidRandomItemsRestricted`, that player doesn't see paid packs and gets another way to get items: direct purchase in the shop (coins or Robux) or the free level-up packs. **The server enforces this, not just the UI.**
2. **Odds shown before every purchase:** every possible outcome (or rarity tier) as a percentage, adding up to 100%, on the pack's screen before you buy.
3. **Trading:** if we ever allow trading items that came from paid packs, only for players where `IsPaidItemTradingAllowed`. There's no trading in the plan.
4. **The maturity questionnaire:** declare paid random items in Creator Hub. Test with Studio's Player Emulator, which can act as a restricted region.

**Free level-up packs** aren't paid random items: nothing is bought. Showing their odds anyway is good practice and costs nothing, so I recommend it.

**This comes later.** The economy (XP, levels, coins, the shop, packs, card-opening screens) is roadmap Phase 7. The character stages here build the cosmetic slots, the item catalog with rarities, and saving what you own and wear, so the shop plugs in later without rework.

## 14. Stage 1, second round: smaller pants, hockey helmet (2026-12-21)

**Your feedback:**
- You loved the models.
- **Smaller pants.**
- You liked the crouched pose (`render_pants_options.png`, bottom row). It's the target for the crouch motion.
- The helmet should look more like a real hockey helmet, with a visor. You sent a reference render; I used it only for shape.

**Changed:**
- **Pants:** 1.40 × 0.55 × 1.00 studs (was 1.55 × 0.95 × 1.10), tucked under the jersey from 1.75 to 2.30 above the ice.
- **Helmet:** a new parametric shell, a little boxy, replacing the cut sphere.
  - A raised brow panel over the face.
  - Two channels over the top, front to back.
  - The bottom edge drops from the brow into ear guards at the sides, and a little lower at the back.
  - Six dark vents (front, sides, back) and six metal rivets (brow and ear guards).
  - The **accent** (trim color) is now a rounded rim along the whole bottom edge, replacing the top stripe. The chin strap runs from the ear guards, also in the trim color.
  - The half visor runs from temple to temple under the brow and is clearer (alpha 0.07).
- `tools/blender/preview_pants.py` renders the pants options, standing and crouched.

**Paint slots for the helmet:** HelmetShell (team), HelmetRim and ChinStrap (trim), vents (dark), rivets (metal), Visor (tint). About 14,000 triangles per skater; the shell alone is 6,300, which gets cut down before import.

**Third round (2026-12-21):** you asked for a slightly less bulky helmet, maybe with a curve for the ears.
- **The shell is about 7% slimmer:** 0.585 × 0.645 × 0.645 (was 0.63 × 0.68 × 0.69). It's 0.05 thick (was 0.06), and the brow panel is lower. It still clears the head: the inner surface is at least 0.519 studs from the head's center (the head's radius is 0.5).
- **The bottom edge arches 0.2 studs up over each ear,** so the ear guard curves down in front of the ear and behind it.
- The ear guard's rivets and the chin strap's anchor moved forward onto the front part of the ear guard.

**Fourth round (2026-12-21), helmet approved:** you didn't like the vents sticking out and wanted the ear curves slightly farther forward. You called the rest "perfect".
- **Vents are flush:** each one is now a thin dark patch shaped to the shell's surface, 0.004 studs above it, instead of a raised block.
- **The ear arch moved about 7° forward,** to 79–121° around the head (was 86–128°). The temple drop and the ear guard's rivets and chin strap anchor moved with it.
- The helmet design is final for stage 1. Next is cutting triangles (the shell is about 6,300), then the import (stage 2), after you agree to the upload.

## 15. Jersey lettering font (2026-12-21)

You asked for a varsity or vintage varsity font for the name and number.

**Roblox has no varsity font.** None of the ~40 fonts that ship with Studio are collegiate block (checked in `content/fonts/families`). Creators can't upload their own font files to use as a TextLabel font, and the Creator Store search found only 3D-text models, no varsity font.

**Choice: Graduate** (Google Fonts, SIL Open Font License, free for games, including commercial use). It's a collegiate block slab font. It's stored at `assets/fonts/Graduate-Regular.ttf` with its license at `assets/fonts/OFL_graduate.txt`. I compared it with Alfa Slab One and Holtwood One SC (both OFL, also in `assets/fonts/`); those are heavier slabs that look less varsity. The preview thickens Graduate a little so it reads like chunky twill lettering.

**How it gets into the game (stage 4):** names are typed by players, so the lettering can't be baked into the jersey. Plan: a **letter sheet**, one uploaded image with A–Z, 0–9 and a few symbols drawn in Graduate. The client builds each name and number from per-letter ImageLabels (ImageRectOffset/Size) on the SurfaceGui. The fill and the outline come from two sheets, each tinted with ImageColor3, so every kit picks its own colors (red: white with a dark outline; blue: white).
- The text is filtered on the server before anything is drawn, as planned in §6. The letters only display the already-filtered string. A filtered "#" is drawn as a "#" glyph.
- The sheets are a permanent upload to your account, so I'll ask before uploading.
- Allowed characters: A–Z, 0–9, space, `-`, `.`, `'`. Names are shown in uppercase; numbers are 0–99.

## 16. Long names and the jersey nickname (2026-12-21)

You approved Graduate and the models, and asked how longer usernames scale, suggesting a nickname feature.

**Fitting rule** (`tools/blender/preview_names.py`, `render_name_lengths.png`; the game will use the same rule). The name gets up to 1.30 studs across the upper back.
1. A name that fits is drawn at full size. In Graduate, that's up to about 11 letters.
2. A longer name gets narrower letters at the same height, down to 65% width, like real jerseys. That covers up to about 17 letters.
3. Past that, the whole name shrinks. A 20-letter name ends up at 57% width and 88% height and is still readable from behind.

**Jersey nickname (recommended):**
- The back of the jersey shows a **jersey name** the player picks in the locker room, together with their number.
- Until they pick one, it defaults to their Roblox username in uppercase, with `_` shown as a space. Usernames are always A–Z, 0–9 and `_`, so every default can be drawn.
- **Rules:** 1–16 characters; A–Z, 0–9, space, `-`, `.`, `'`; shown in uppercase; no leading, trailing or double spaces.
- **Number:** 0–99, plus "00". Teammates can share a number; it's a casual game.
- **Filtering:** the server runs TextService `FilterStringAsync` from the player, then `GetNonChatStringForBroadcastAsync`. If the filter fails, nothing is drawn (the name is blank); a raw name is never shown. A filtered name shows its `#`s.
- **Limits:** one change per 60 s, enforced on the server. The name is saved in the profile and refiltered when the player joins.
- The name is a jersey label only. Display names stay as Roblox shows them everywhere else, such as the scoreboard and kill feed. Whether the scoreboard should use the jersey name is an open question for later.

**Triangle trim:** helmet shell 3,360 (was 6,336), collar 432 (was 960). That's about 10,500 per skater (was 14,000), with no visible change in the renders.

**Models approved for import.** Stage 2 next: upload through Open Cloud after your explicit go-ahead on the upload itself.

## 17. Stage 2: import and swap (2026-12-21)

You gave the go-ahead to upload and to make the swap in the game.

**Export:** `tools/blender/export_character.py` writes `assets/export/SkaterBody.glb` and `SkaterBody_pieces.json`.
- One mesh per paint slot: Jersey (with sleeves), Pants, Hem, Wide, Thin, Collar, Head, Face, Shell, Trim (rim and chin strap), Vents, Rivets, Visor.
- About 13,000 triangles in all; the largest mesh, the helmet shell, has 3,360 (Roblox's limit is 20,000 per mesh).
- The materials are white, apart from the face image. Units are studs.

**Uploads** (to your account, creator user 87280974):
- Model **111507477881584**, "Breakaway Skater Body", approved by moderation.
- The importer uploaded the face image on its own: **112565949104748**.
- One upload in total.

**Import checks:**
- **Sizes:** every piece matches the export to 0.001 studs.
- **Rotation:** the importer turned the model 49° (expected; nothing to fix). It also left each mesh's front at +Z in its own frame. The template turns each piece by half a turn, and the body is left–right symmetric, so that's exact: layout error 0.00005 studs.
- **Colors:** the import was default grey, which is fine because the game paints every piece.

**Template:** `ReplicatedStorage.SkaterParts.Skater` was rebuilt from the import.
- 13 MeshParts plus the same invisible Origin. They're anchored and can't collide, be queried or be touched.
- Paint attributes: kit keys, plus Skin, Face, Dark, Metal and Glass.
- Slot attributes: Jersey, Pants, Head, Face, Helmet.
- The old toy body is kept as a backup in `ServerStorage.SkaterLookBackups.Skater_Toy`.
- **Face fix:** with `MeshPart.TextureID`, the image's clear parts showed black. The face now uses a SurfaceAppearance (ColorMap = the face image) in **AlphaMode Overlay**, which draws the image over the part's color, so any skin tone works.

**Code:**
- `Config.Look`: `Kits.Home` (blue on blue, white stripes, white trim) and `Kits.Away` (red on red, dark and white stripes, dark trim), plus `DefaultKit`, `Dark`, `Metal`, `Skin` (now 255,214,170), `GlassColor` and `GlassTransparency` (0.8). `White` was removed; nothing else used it.
- `SkaterLooks` paints kit pieces from the kit of the skater's `Team` attribute and repaints them when the team changes. It no longer uses the Root's color. Goalies still keep their boxes.

**Tested (playtest with bots):**
- Home bot in blue and Away bots in red, with faces showing.
- A bot switched from Away to Home turned blue.
- Your own body is still hidden on your screen.
- No errors in the console.

**Not yet:** name and number on the back (stage 4, with the letter sheet), crouch and jump motion (stage 5), goalies (stage 7). The faceoff-stance pose is unchanged.

## 18. Stage 4 plan: names and numbers on the jersey (2026-12-21, for your OK)

Order agreed: names and numbers, then crouch/jump, then goalies.

**What you'd see:** every skater's jersey name across the upper back and their number below it, in Graduate, plus the number on both shoulders (the sleeves' outer faces), as in the renders. Away: white with a dark outline. Home: white, no outline (like the blue render). Long names fit by the §16 rule (narrower letters first, then smaller).

**How it works:**
1. **Letter sheets (2 image uploads).** A script (`tools/blender/make_letter_sheet.py`, Python with PIL) draws A–Z, 0–9, `-`, `.`, `'`, `#` in Graduate onto a 1024×1024 sheet twice:
   - a **fill** sheet (white letters);
   - an **outline** sheet (the same letters grown by a few pixels).
   It also writes each letter's spot and width to a small Luau module (`ReplicatedStorage.JerseyGlyphs`). Then I upload both sheets.
2. **Drawing (client, SkaterLooks).** Each body gets 4 invisible, look-only plates: back name, back number, and two shoulders. Each plate carries a SurfaceGui that builds the text from per-letter ImageLabels:
   - the outline layer under the fill layer, each tinted by the kit (`Config.Look.Kits[team].Text` / `.Outline`);
   - lit like the body (LightInfluence 1).
   About 60 small images per skater, which is light. The plates move with the body like every other piece, so the goal replay shows them too.
3. **Data (server, new `JerseyService`).** Each skater model gets `JerseyName` and `JerseyNumber` attributes, which SkaterLooks reads and redraws on change.
   - The **default** name is the Roblox username in capitals, with `_` shown as a space. The default number comes from the user ID (1–98), so teammates rarely match.
   - **Changing it:** a RemoteFunction `SetJersey(name, number)`. The server checks the rules from §16: 1–16 characters from the allowed set, number 0–99 or "00". It allows one change per 60 s, then filters the name with `TextService:FilterStringAsync` → `GetNonChatStringForBroadcastAsync`. If filtering fails, the name is blank.
   - **Saving:** a new minimal **PlayerProfile** module saves `{ jerseyName, jerseyNumber }` in a DataStore under key `User_<UserId>`, with `{UserId}` passed for right-to-be-forgotten requests (see the setup steps below). It's loaded on join; saved names are filtered again on every join, as Roblox requires. Cosmetics, XP and coins (stage 6 and Phase 7) extend this same profile later.
4. **Editing UI (temporary, until the locker room exists).** A small "Jersey" panel opened with **J**: a name box, a number box, a preview of how the name will fit, and Save. It shows the server's answer (saved / wait N s / not allowed).

**Setup you'll need to do:**
- Turn on **Enable Studio Access to API Services** (Game Settings → Security) so saving works in playtests.
- Later, before launch, add the `User_{UserId}` template in Creator Hub → Data Stores Manager → RTBF Deletion.

**Tests:**
- Names of 1, 11, 16 characters, and characters that aren't allowed.
- A number above 99, and "00".
- The rate limit, filter failure (simulated), and a team switch recoloring the text.
- Save, rejoin and load (in Studio with API access).
- The text facing the right way on the back and shoulders, and the replay showing it.

**Risks:**
- Text on the rounded jersey back: the plate sits a hair off the flat part of the back. The bevel is 0.22, so the name stays inside the flat area.
- Very thin letters can shimmer at a distance; mipmaps and the outline help.
- In Studio, the filter often passes everything, so real filtering is only fully tested in a live server.

### 18.1 Stage 4 built (2026-12-21)

**Uploads:**
- Letter sheets: fill **70984962878691** and outline **114968020864079**, both approved. Made by `tools/make_letter_sheet.py`, saved in `assets/jersey/`.
- Graduate at 132 px: cap height 113 px; strokes 3 px for the fill and 10 px for the outline.

**New:**
- `ReplicatedStorage.JerseyGlyphs` (generated) and `ReplicatedStorage.JerseyRules`.
- `ServerScriptService.PlayerProfile` (DataStore "PlayerProfiles", key `User_<UserId>`) and `ServerScriptService.JerseyService` (the `SetJersey` RemoteFunction).
- `StarterPlayerScripts.JerseyLettering` and `StarterPlayerScripts.JerseyPanel` (J). (Replaced by the Customize screen and `SaveLook` on 2026-12-22, see LOBBY_PLAN.md §12.)

**Changed:**
- `Config.Look` gets `Kits.*.Text` / `.Outline` and a `Jersey` section.
- `SkaterLooks` adds 4 plates per body.
- `ReplayController` turns jersey text back on in its copies.
- `StickInputController` frees the mouse while `MenuOpen` is set.

**Tested (playtest, bots and the remote called from the client):**
- **Jerseys:** BISCUIT 88 on the red kit, white with a dark outline. MACKENZIE-JONES 42 on the blue kit, no outline; the 15 letters are squeezed and fit. The shoulder number reads from the side (LI 12). Your own text is off on your screen.
- **Rules:**
  - `bad$name` → refused ("Letters, numbers…"). 25 characters → refused. Number 100 → refused.
  - `"  sniper   kid "` / `07` → SNIPER KID 7.
  - A second name within 60 s → "again in 60 s". A number-only change (00) is allowed.
- **Panel:** J opens it with a preview in your kit, frees the mouse and turns off the skating controls; J closes it and restores both.
- **Console:** no errors.

**Not tested yet:**
- Saving and loading across a rejoin. **Studio access to API Services is off**, so loading fails 3 times (about 3 s), then falls back to the default name; changes say "couldn't save".
- The goal replay showing the text.
- Real filtering, which only fully happens on a live server.

## 19. Slimmer proportions (2026-12-21, proposal)

You said the models feel a little chunky: the head should be slightly smaller and the body thinner from stomach to back. The shoulder width stays.

`build_character.py` now has `PROPORTIONS = (head, depth)`:
- The head group (head, face, helmet, visor, strap) shrinks evenly toward the neck (y 4.25).
- The body (jersey, sleeves, bands, pants, collar) gets thinner front to back only; width and height stay.
- `BREAKAWAY_PROPORTIONS="0.85,0.8"` overrides it for test renders. The committed default is still (1, 1).

**Round 1 (rejected):** 12% on the head plus width and depth together. That was the wrong direction (width), and a 12% head change didn't read.

**Round 2:** A current, B head −15% / depth −20%, C head −25% / depth −30%, front and side.

**Once you pick one,** I'll make it the default and redo stage 2 for the body:
1. Re-export and upload a new model; one more permanent asset (the old one stays unused).
2. Rebuild the template.
3. Move the back text plates in to the new back (`Config.Look.Jersey.BackZ`). The shoulder plates stay, because the width doesn't change.

The hitbox doesn't change.

**Round 3 (picked B, plus a V shape):** you picked B (head −15 %, depth −20 %) and asked for a slightly skinnier torso with the shoulders kept wide, like the Puck reference.
- `TAPER` in `build_character.py`: the jersey keeps its full width down to y 3.45 (just under the sleeve caps), then narrows in a straight line to `waist` of its width at the hem (y 2.25).
- The stripes follow the taper. The sleeve caps don't move. The pants narrow to 86 % width.
- Compared V1 (waist 80 %) and V2 (waist 70 %). **You picked V2; it is now the default** (`BREAKAWAY_WAIST` overrides it).
- In the game, the back text moves to the new back at `BackZ` 0.48. The name and number stay above the narrowing (names) or inside it (the number at 3.12–3.72 has ≥1.55 studs of width).

**Swapped in (2026-12-21): B + V2.**
- **Uploaded model 96326020979019** "Breakaway Skater Body v2" (approved). It's 13,076 tris; the extra tris over v1 come from the edge ring added for the taper.
- **Template:** `ReplicatedStorage.SkaterParts.Skater` was rebuilt from it. Paint/Slot attributes and the face's SurfaceAppearance are copied from the v1 pieces. The layout check is off by only 0.00005 studs and the sizes are exact.
- **Backup:** v1 is kept as `ServerStorage.SkaterLookBackups.Skater_BlenderV1`.
- **Config:** `Config.Look.Jersey.BackZ` 0.6 → 0.48. The shoulder plates are unchanged.
- **New sizes:** jersey 2.42 × 2.0 × 0.96, waist 1.19 wide; pants 1.20 × 0.55 × 0.80; head 0.85.
- **Playtest:** all four bodies spawned with no console errors. Visual check passed: the V shape reads from the front, back and side; back name and number sit on the thinner back; shoulder numbers and the face are fine.

## 20. Stage 5: crouch, sprint lean and jump motion (2026-12-21)

### What it does
Other players' bodies show what their skater is doing:
- **Sprint lean** (your call): a slight 8° forward lean while sprinting (Shift), from the `Sprinting` attribute.
- **Crouch** while carving (Ctrl), using the pose you picked in `render_pants_options.png` (bottom row). The upper body sinks 0.35 and leans forward 20° around the hips. It eases in and out (about 0.1 s).
- **Jump:**
  - a tuck in the air (pants pull up under the jersey, slight forward lean);
  - a quick squash on landing that springs back (about 0.15 s).
- **Knockdown:** unchanged. While down, the pose goes back to standing, so the tumble looks the same as today.

### How it works
- **Driven by state the simulation already has.** `Carving` and `Airborne` are attributes on each Root, set every step. Nothing new is sent over the network. Landing is the moment `Airborne` goes from true to false.
- **New pure module `SkaterPose`** (StarterPlayerScripts). Each frame it takes a skater's state and `dt` and returns three CFrame offsets, one per group:
  - **legs:** Pants;
  - **torso:** Jersey, Hem, Wide, Thin, Collar and the 4 text plates;
  - **head:** Head, Face, Shell, Trim, Vents, Rivets, Visor.
- **Pose rules:**
  - The torso rotates about the hips (2.30 above the ice) and sinks.
  - The head rides on the torso, then tilts back about the neck (about 12° at full crouch), so the face still looks ahead instead of at the ice.
  - The pants stay put while crouching: the jersey slides down over them, which reads as bent legs without changing any part sizes.
- **SkaterLooks:** each piece gets a group when the body is built. The per-frame line changes from `drawn * offset` to `drawn * groupPose * offset`, so it stays a single BulkMoveTo with no new instances.
- **Tunables** go in `Config.Look.Pose`: Sink 0.35, Lean 20°, HeadLift 12°, CrouchTime 0.10, TuckLift 0.20, TuckLean 10°, LandSink 0.25, LandLean 8°, LandTime 0.12.

### What doesn't change
- **Hitbox and gameplay.** This is look only. The Root, stick, puck and checking are untouched. (Puck lets the puck pass under a crouching player; we don't, because that would be a gameplay change.)
- **Your own view.** Your body is hidden in first person. The camera already dips when you carve, and that stays as is.
- **Replays.** They record the drawn pieces, so crouches and jumps show in goal replays automatically.

### Limitations
- **Rigid pieces:** no bending or real legs. Knees are implied by the jersey covering the pants.
- **No squash before takeoff.** The jump leaves the ice on the key press; a wind-up would mean delaying the jump, which would hurt the feel. The tuck starts as the body leaves the ice instead.
- **Timing for other players:** `Carving` and `Airborne` for them arrive with the same delay as their position, so the pose stays in sync with where they're drawn. To be checked in the playtest.

### Testing
- **Dev-only hook:** `ServerStorage.TestBotInput(name, {carve=, jump=}, seconds)` makes a bot carve or jump on demand.
- **Captures:** a bot standing, crouched, mid-jump and landing, from the front and side. Then check that a knockdown during a crouch looks like today, that a replay shows the motion, that your own body stays hidden, and that the console is clean.
- **Live test:** you carve and jump around a bot, and ideally a second player watches you (Studio local server with 2 players).

### Files
- **New:** `StarterPlayerScripts/SkaterPose.luau`.
- **Changed:** `SkaterLooks.client.luau` (groups and the pose step), `Config.luau` (`Look.Pose`), `DevTestHarness.server.luau` (the test hook).

### Built and tested (2026-12-21)
You confirmed the crouch is the carve, and asked for the slight lean while sprinting. Built as planned, except that no test hook was needed: scripted bots already take Carve, Sprint and Jump through `CmdFlags`.
- **New:** `StarterPlayerScripts/SkaterPose.luau`.
- **Changed:**
  - `SkaterLooks.client.luau`: each piece gets a group, and the per-frame pose is `drawn * groupPose * offset`.
  - `Config.Look.Pose`.

**Playtest (bots, drawn poses sampled every frame on the client):**
- **Carve:**
  - the torso sinks 0.35 and leans 20° toward the way the skater faces;
  - the head tilts back 12° (8° net);
  - the pants stay put;
  - releasing eases back in about 0.3 s.
- **Sprint:** eases to an 8° lean and back.
- **Jump:** the pants tuck up 0.19 and the lean is about 10°. On landing the torso sinks about 0.18 with an 11° lean and is upright again about 0.3 s later.
- **Knockdown:** with DownFrames set while carving, the body goes straight (the tumble is unchanged); the crouch comes back afterward.
- **Other checks:** your own body stays hidden; the console shows no errors.

**Not tested here:**
- A goal replay. It records the drawn pieces, so it should show the poses.
- A second real player watching you, which needs a 2-player local server.

**Noticed (not new):** on a bot's takeoff, the drawn body lags the hitbox by about 1 stud for about 0.1 s. The body smoothing treats the jump's sudden rise like a correction. This was already there before this stage.

## 21. Stage 7 plan: goalie model (2026-12-21, proposed)

### The rule: what a shooter sees is what blocks
The goalie's puck collider (`SkaterFactory`, `Config.Goalie`) is fixed gameplay, tuned in playtests. Seen from the front:
- **Pads:** two boxes from the ice to 1.5 high, 2.86 across together (PadSpanScale 1.3 × 2.2).
- **Five-hole:** a gap 0.6 wide and 0.9 high between the pads.
- **Body:** 2.2 wide from 0.9 up to 5.65.
- **Upper corners:** open beside the body above the pads. The net is 6 × 4, so a shooter beats the goalie there or low beside the pads.

The model is drawn to fill exactly that shape:
- the pads' front faces sit on the front of the pad colliders;
- the five-hole is a real visible gap;
- **nothing sticks out where the collider isn't** (gloves included), and nothing is missing where it is.

Above the crossbar (4) the collider barely matters; the head and mask sit there. `G` (goalie boxes) still overlays the colliders, which is how the match gets checked.

### What it looks like (same style as the skaters, team kits)
- **Stance:** a wide ready crouch: knees bent, pads square to the shooter on the ice, chest slightly forward, head up at about 4.6.
- **Leg pads:** tall, white with team-color stripes, knee rolls and an outer roll, 1.13 wide each.
- **Goalie pants:** wide; their bottom edge closes the top of the five-hole at 0.9.
- **Chest and arms:** a jersey over a bulky chest protector with big shoulder caps, all inside the 2.2 body width.
- **Glove and blocker:** held at the sides of the chest, also inside 2.2. The catching glove opens toward the shooter; the blocker faces out.
- **Mask:** a goalie mask (rounded shell with a wire cage) in the team color, with the face visible behind the cage. Masks are an obvious later cosmetic slot.
- **Stick:** the normal drawn stick, because the goalie's physics stick is the normal one. A bigger goalie paddle would show blocking that doesn't happen.

### How it's built (the same pipeline as the skaters)
1. **Blender renders** (`tools/blender/build_goalie.py`, sharing the skater's parts and style): front, side and back in both kits, with the collider boxes drawn as wireframes over them to show the match. **No uploads.** You approve or adjust.
2. **Import and swap:** export one mesh per paint slot, upload (one new asset), and build `ReplicatedStorage.SkaterParts.Goalie`. SkaterLooks builds goalies from it (today it skips them and they keep the box); kit colors come from the team.
3. **In game:** check the match with `G`, shots on every pad, the five-hole and the corners, replays (the goalie box gets swapped for the look), and the cost with 2 goalies.

### Motion (small; part of step 3)
The goalie only slides, so the pose stays the ready crouch, plus a slight lean in the slide direction when moving fast. A save "flinch" or butterfly would change where it blocks, so those are out unless the collider changes with them.

### Limitations
- **Static pose:** the collider is a fixed shape, so no butterfly, splits or diving.
- **Goalie sticks** stay normal size unless we later change the physics stick for goalies (gameplay).

### Your answers (2026-12-21)
- **No glove or blocker.** Goalies just have the stick, like the skaters (no gloves). The pads do most of the saving, then the body, and the stick sometimes. The arms end in short sleeve caps holding the stick, like the skaters.
- **Mask:** very modern. You'll send reference images, used for shape only.
- **Jersey:** name and number, like the skaters. Proposal:
  - a short list of made-up goalie surnames;
  - one picked per match for each team, the same on every screen;
  - a classic goalie number (1, 30, 31, 35…);
  - set as JerseyName / JerseyNumber by JerseyService, which skips goalies today.
- **"Widen":** to be confirmed (see the question below). The collider is gameplay, so it only changes on your call.

### Step 1, round 1: style renders (2026-12-22)
- **Your choices:**
  - option 3, slightly wider leg pads (height maybe later);
  - mask references sent (a modern one-piece mask with a cage), used for shape only.
- **New script:** `tools/blender/build_goalie.py`. It loads build_character.py's helpers and writes `assets/goalie/goalie.blend` and `render_*.png`. Nothing is uploaded.
- **Pads:** PadSpanScale 1.3 → **1.4** (`BREAKAWAY_PAD_SPAN`). Each pad is 1.24 wide (was 1.13); the five-hole stays 0.6 × 0.9. The game's `Config.Goalie.PadSpanScale` changes at the swap (step 2), with a scoring check.
- **Body:**
  - Padded arms hang at the sides (no gloves), so the 2.2 width reads as shoulders and arms instead of one block.
  - The torso is 1.50 wide.
  - The pants run from 0.90 to 2.30; their bottom closes the five-hole.
  - The upper body leans 8° forward in a ready stance.
- **Mask:**
  - a longer team-color shell with a ridge on top;
  - cheeks that wrap forward around the cage;
  - a chin that drops and juts out below the cage;
  - a lower back plate, ear holes and top vents;
  - a cage that sticks out and narrows toward the chin.
- **Collider check** (`render_goalie_collider.png`, orange wireframes): pads and five-hole match, and the body fills the 2.2 width up past the crossbar. The collider runs higher (to 5.65) than the head, but that's above the net.
- **Size:** about 20,400 tris per goalie (two on the ice). The cage tubes and mask shell can be trimmed at export if needed.
- **Names in the renders** (HALVORSEN 30, MOREAU 1) are made-up stand-ins.

### Step 1, round 2: pads B and the skater body (2026-12-22)
- **Pads:** you picked option B, low and wide. `PadSpanScale` 1.7 (3.74 across both pads, 1.57 each) and `PadHeight` 1.0; the five-hole stays 0.6 × 0.9. These are the build_goalie.py defaults now; `BREAKAWAY_PAD_SPAN`/`BREAKAWAY_PAD_HEIGHT` override them.
- **Body:** you asked for the same look as the skaters, just with pads. The goalie now uses the skater's own torso, sleeves, bands, collar, V taper, depth and head size (constants from build_character.py). The mask moved up 0.30 onto the skater's head.
- **Two pants styles rendered** (`BREAKAWAY_GOALIE_PANTS`):
  - 1 `skater`: the skater's pants; the body floats above the pads, like Puck.
  - 2 `long`: skater-width pants down to the pads.
- **Open:** the hit box (2.2 wide from 0.9 up) no longer matches the drawn body. It blocks empty air beside the waist and, in style 1, in the gap between the pads and the pants.

### Step 1, round 3: floating body, crouched (2026-12-22)
- **Your choice:** pants style 1 (skater pants, floating), with the body brought down close to the pads in a goalie crouch.
- **Crouch, baked into the look** (build_goalie.py `CROUCH_*`):
  - the body drops 0.60, so the pants bottom goes from 1.75 to 1.15 (pads top at 1.0);
  - the torso leans 15° forward around the hips;
  - the head counter-leans 60% of that to stay up.
- **Measured** (Roblox studs, ice = 0):

  | Piece | Height |
  |---|---|
  | pads | 0 to 1.0 (±1.86 wide) |
  | pants | 1.15 to 1.70 (±0.60) |
  | jersey | 1.57 to 3.67 (±0.85) |
  | arms | 2.72 to 3.63 (±1.21) |
  | mask top | 4.67 |

  The goal is 4.0 to the underside of the crossbar, so the shoulders sit just below the bar and the mask reaches about 0.67 above it (`render_goal_height*_crouch.png`).
- **Open:** the hit box still has to be fitted to this look (it's 2.2 wide from 0.9 to 5.65 now).

### Step 2a: hit box fitted to the look (2026-12-22)
- **Your answer:** fit the hit box to the drawn body.
- **Built** (Studio and /scripts identical, by hash):
  - `Config.Goalie`: `PadSpanScale` 1.7, `PadHeight` 1.0, `FiveHoleWidth` 0.6. `FiveHoleHeight` and `BodyWidthScale` are replaced by `BodyBoxes`:

    | Box | Half-width | Height | Front / back |
    |---|---|---|---|
    | Waist | ±0.75 | 1.15 to 2.72 | −0.65 / 0.45 |
    | Chest | ±1.21 | 2.72 to 3.67 | −0.92 / 0.45 |
    | Head | ±0.58 | 3.67 to 4.67 | −1.38 / 0.13 |

  - `SkaterFactory`: `hitboxPart` takes an optional front/back; goalies get PadLeft, PadRight, Waist, Chest, Head.
  - `GoalieSim`: "low shot" now means under `PadHeight`.
  - `DebugOverlay` G shows the three body boxes in cyan.
- **Found and fixed while testing:** the goalie kept turning to face the puck *during* a shot (up to 60° at 540°/s). On the glove side that swung the near pad back toward the goal line, and it steered low shots in (one side 8/8 saved, the other 1/8, in both the old and new shapes). The goalie now **holds its facing during a shot** (squared to where the shot came from).
- **Shot set:** 60 shots, Normal, 45 studs/s, from 12 out straight in front:
  - 16 low corners (aimed 2.0–2.7 from the middle at the goal line);
  - 8 five-hole;
  - 16 mid corners (1.8–2.6 out, 1.3 and 2.4 high);
  - 12 high (1.5–2.7 out, 2.8 and 3.6 high);
  - 8 body.

  Saves:

  | | Total | Low | Five-hole | Mid | High | Body |
  |---|---|---|---|---|---|---|
  | Old shape (1.3 × 1.5 pads, one 2.2 box) | 32/60 (53%) | 8/16 | 7/8 | 5/16 | 4/12 | 8/8 |
  | Fitted boxes | 31/60 (52%) | 9/16 | 8/8 | 4/16 | 2/12 | 8/8 |
  | Fitted + held facing | **36/60 (60%)** | 14/16 | 6/8 | 5/16 | 3/12 | 8/8 |

- **Reading it:** low corners are now mostly the pads' (as in Puck). Goals come from mid and high corners beside the narrow waist and the head. This set is harsher than the §13 mix (§13 Normal was 75% there), so the difficulty presets may need a look after a playtest.

### Step 2b: goalie look swapped into the game (2026-12-22)
- **Export:** `tools/blender/export_goalie.py` → `assets/export/GoalieBody.glb` + `GoalieBody_pieces.json`. 14 paint slots, 20,416 tris; the crouch is baked in.
- **Upload:** model 134417553276542 "Breakaway Goalie Body" (approved), inserted as `ServerStorage.GoalieBodyImport`.
- **Template:** `ReplicatedStorage.SkaterParts.Goalie`, built like the skater one (Origin at the root's center, each piece at its exported center, size error < 0.0001). Paint / Slot per piece:

  | Piece | Paint | Slot |
  |---|---|---|
  | Jersey, Hem, Wide, Thin, Collar | kit | Jersey |
  | Pants | Pants | Pants |
  | Head | Skin | Head |
  | Face | Face (+ the skater's SurfaceAppearance) | Face |
  | Mask | Shell | Mask |
  | Cage | Metal | Mask |
  | MaskVents | Dark | Mask |
  | PadBase | PadBase | Pads |
  | PadTrim | PadTrim | Pads |
  | PadBoot | Dark | Pads |

- **Code** (Studio and /scripts identical, by hash):
  - `Config.Look.Kits` gain `PadBase` (white) and `PadTrim` (team color). `Config.Look.GoalieCrouch` = { Drop 0.60, Lean 15 }.
  - `SkaterLooks` draws goalies from the goalie template:
    - no SkaterPose motion (the crouch is baked in);
    - lettering plates ride the crouch;
    - no name tag.
  - `ReplayController` records the goalie's drawn body (it used to record the Root box).
  - `JerseyService` gives each goalie a made-up surname (22 invented names) and a number (1, 30, 31 or 35) when it's built for a match. The two goalies never share a name or number.
- **Checked in a playtest:**
  - Both goalies are drawn in team colors, and their Root boxes are hidden.
  - Names: OSTRANDER 30 and FAIRHOLM 31.
  - Front close-up: mask, cage, face, shoulder number and pads. Back: number on the leaned jersey.
  - The hit boxes, made visible on the client, sit right over the drawn body.
  - A match goal replay copies both goalie looks and hides the real ones.
  - Console: only the expected DataStore warnings.
- **Fix (your report): names and numbers floating in replays.** During a replay the real bodies are hidden through their parts' transparency, but that doesn't hide their GUIs. The jersey plates and the name tag over other skaters kept showing where the real goalie and opponent stood, away from the replayed bodies (this was already true for skaters before the goalie work). `ReplayController` now also switches off every GUI under the real looks during playback and restores it after. Checked: during a replay 17/17 real GUIs were off and the replay copies showed their own lettering; afterwards the same 13 were back on (your own 4 stay off as before).

## 22. Body v3: loose jersey and two legs (2026-12-23)
You brought `reference_images/BreakawaySkater.glb` as a base: keep our smooth style, head and helmet, take its loose jersey and legs.

**Your choices:** straight hem (not flared, not tucked), no helmet stripe, the head floating with the smallest gap (lifted 0.10, about 0.04 of clear space).

**Skater, in the game:**
- **Scripts:** `tools/blender/preview_loose.py` (shape and renders, `assets/character/loose/`) and `export_loose.py` (`assets/export/SkaterBodyV3.glb`). 16 pieces, 16,208 tris.
- **Upload:** model **104421956418212** "Breakaway Skater Body v3" (approved).
- **Template:** `ReplicatedStorage.SkaterParts.Skater` rebuilt from it (position error under 0.0001). v2 is kept as `ServerStorage.SkaterLookBackups.Skater_BlenderV2`.
- **Legs** are separate pieces (LegL, LegR, CuffL, CuffR) so they can move on their own later. Cuffs use the kit's `Wide` color.
- **Config.Look:** new lettering spots in `Jersey` with `ShoulderTilt`; `GoalieJersey` has the goalie's own.
- **Code:** `SkaterLooks` tilts the shoulder numbers with the sleeves; `SkaterPose` knows the new leg pieces.
- **Checked in a playtest** with display-only skaters: both kits, short and long names, shoulder numbers, crouch, sprint lean, jump tuck.
- The sleeves reach 1.32 to each side (v2: 1.21; the hit box is 1.10). The hit box did not change.

**Goalie, in the game:**
- **Shape:** the same jersey, a little narrower (0.92), sleeves at 18 degrees, short legs that stop above the pads so the five-hole stays open. Pads, mask and crouch unchanged. The hit boxes did not change; half widths are body 0.75 and sleeves 1.20, against boxes of 0.75 and 1.21.
- **Scripts:** `tools/blender/preview_goalie_loose.py` (`assets/goalie/loose/`), then `export_goalie.py` on `goalie_loose.blend` (`assets/export/GoalieBodyV2.glb`). 15 pieces, 22,596 tris.
- **Upload:** model **88844959479140** "Breakaway Goalie Body v2" (approved).
- **Template:** `ReplicatedStorage.SkaterParts.Goalie` rebuilt (position error under 0.0001). v1 is kept as `ServerStorage.SkaterLookBackups.Goalie_BlenderV1`.

**Lobby:** rebuilt with `LobbyBuilder`, so the locker room shows the new jerseys (1,243 instances before and after). The shelf helmets are taken from 0.10 higher (`LobbySections`), since the head moved up.

**Checked in a playtest** (match with two bots): both goalies with names and numbers, a knockdown, a goal replay with every piece of all five bodies, the locker room, no new console errors.

**Not checked:** a second real player, the frame rate with six skaters, the save percentage (the hit boxes are the same).

**Next:** head turning with free look (about 80 degrees each side); new sprint and carve motion (plan first).

## 23. Head turning with free look (2026-12-23)
While you hold right mouse, your head turns to where you look on other players' screens, and eases back when you let go. Look only: the simulation, stick and hit boxes don't read it.

- **Limits** (`Config.Look.HeadTurn`): 80 degrees to each side (the view itself goes to 180, straight behind; it was 120 until the user asked for it), 25 up, 12 down (the chin sits just above the collar).
- **How it works:** `CameraController` gives the free look to `HeadLook` (client), which sends it only while it changes, at most 15 times a second. `HeadLookServer` checks and limits it and sets `HeadYaw` / `HeadPitch` on that player's own skater model. `SkaterPose` turns the head group around the neck, after the lean. Knocked down, the head goes straight.
- **Tested:** seven poses by eye (both sides, up, down, crouched): no clipping. Server: values too big are limited; NaN, infinity, text and nothing are ignored; 300 messages at once are cut off. Right mouse button to server attribute, with a stand-in for the mouse movement (Studio's fake mouse gives none while the mouse is locked): the head turned and came back to exactly 0.
- **User's two-player test (2026-12-23):** "The head movement looks great."
- **Not included:** puck tracking (left click) doesn't turn the head; no shoulder turn past the limit; goalies don't turn their heads.

## 24. Leaning into turns (2026-12-23)
The user wanted no leg animation; the sprint lean and the carve crouch stay as they were. New: the upper body leans left or right into a turn (`SkaterPose`, from the Root's `TurnVel`). Look only.

- **Numbers** (`Config.Look.Pose`): 15 degrees carving, 4 in a normal turn, none in the air. The head takes back 60% of it. `RollFullAt = 0.7`: W + A/D together only reaches 71% of the turn rate, so that already gives the full lean.
- **Tested:** pictures from behind, in front and low down (no gap at the waist); on a real skater, W + Ctrl + A then D leaned left, then right, at the full amount; a normal turn gave 4.

## 25. Goalie motion (2026-12-23)
Three small movements (`GoaliePose`, `Config.Look.GoalieMotion`), look only. The legs, pads and hit boxes don't move, so they are kept small.

- **Mask follows the puck:** up to 40 degrees past where the body faces, 10 up and down.
- **Slide lean:** up to 4 degrees the way it slides.
- **Ready bob:** 0.05 studs, 0.6 a second, 1.2 with the puck within 30 studs; it holds still while a shot is coming.
- **Tested in a bot match** with placed pucks and shots to both sides: the mask pointed at the puck up to its limit, the lean went the right way, the bob stopped for shots. The lean and bob moved the top of the mask 0.20 studs at most. The mask's turn comes on top of that: turned fully to one side it sticks out up to about 0.2 past its hit box (worked out, not measured).
- **Left out:** butterfly and glove saves, because the hit boxes would have to move too.
- **Not tested:** a replay with the new motion, the frame rate with six skaters.

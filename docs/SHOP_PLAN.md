# Shop plan

Written 2026-12-24. Status: built and tested in Studio 2026-12-24, products made 2026-12-24. Left: one real purchase in the published game, and the questionnaire.
User, same day: no stick-only pack; Northern Lights ("the aurora one") sold too.
Prices are first guesses; they're meant to be tuned.

## 1. What the shop sells

**Packs, for biscuits or Robux** (inside: the odds in `ReplicatedStorage.Packs`)

| Pack | Biscuits: one / five | Robux: one / five |
| --- | --- | --- |
| Puddle Creek Pack | 300 / 1,350 | 79 / 349 |
| Gold Pack | 750 / 3,375 | 199 / 879 |

**Biscuits, for Robux**

| Biscuits | Robux | A Puddle Creek Pack then costs |
| --- | --- | --- |
| 400 | 99 | 74 Robux |
| 1,000 | 239 | 72 |
| 2,250 | 519 | 69 |
| 4,500 | 999 | 67 |

Buying biscuits must stay slightly cheaper than packs for Robux (user, 2026-12-24);
`ReplicatedStorage.Shop` refuses to load if a price breaks that.

A player with four matches a day earns about 165 biscuits, so a Puddle Creek Pack takes
about two days and a Gold Pack about four and a half.
The Epic Gold Pack stays a reward for the four-week streak only.

**Featured, for Robux**

| Item | Rarity | Price |
| --- | --- | --- |
| Northern Lights (stick) | Legendary | 499 Robux |
| Icicle (stick) | Epic | 299 Robux |
| Grandma's Knit (tape) | Uncommon | 99 Robux |

Robux price by rarity: Uncommon 99, Rare 179, Epic 299, Legendary 499 (user, 2026-12-24).
You get exactly what you see. All three can still be found in packs. Someone who already owns
one sees OWNED and can't buy it again.

**Secret codes**

A box to type a code in. A right code gives biscuits, a pack or an item, once per player.

## 2. Paid random items

The user decided on 2026-12-24 to sell packs and biscuits for Robux from the start. For Roblox
that makes every pack a "paid random item", also when it's paid for in biscuits. So:

- The exact chance of every item is shown before buying (ODDS).
- A duplicate still gives biscuits.
- `ShopServer` asks PolicyService whether the player may buy random items. If not, or while it
  isn't known, the Robux buttons on packs and the BISCUITS tab are hidden and the server refuses
  them. Packs then cost biscuits they earned: the free path Roblox accepts. That's our reading of the rule.
- The game's maturity questionnaire has to say it has paid random items (only the user can).
- Test with Studio's Test > Player Emulator before publishing.

## 3. How it looks

Laid out after the user's reference (a soccer game's shop), in our own style. `ShopScreen`.

- Tabs PACKS, FEATURED, CODES and BISCUITS, with your biscuits on the right.
- PACKS: a row per pack with its picture, a box per rarity with its chance, OPEN 1 and
  OPEN 5. The first press asks SURE?, the second buys and goes straight to the opening.
  ODDS lists every item with its exact chance.
- FEATURED: the sticks turning in 3D. SOON until the product exists, OWNED if you have it.
- Opened with SHOP under DAILY and PACKS, or from the gold shop corner. Not on the ice.
- The reference also has gifts. Not built.

## 4. How it works

- **Biscuits:** the client only sends "buy this pack". The server reads the price, and
  takes the biscuits and adds the pack in one save, so nobody can pay without getting the
  pack or spend the same biscuits twice.
- **Robux:** a developer product per item. Roblox sends the server a receipt; the item and
  the receipt number are saved together, and only then do we confirm it. If saving fails,
  Roblox sends the receipt again. A receipt already in the save gives nothing twice.
- Products rather than game passes, because the item lives in our own save like all others.
  If someone still pays for an item they already own (from the game's page on Roblox, or two
  servers), they get its value in biscuits. Products stay unlisted there to avoid this.
- **Codes:** checked on the server only, so they can't be read out of the game. They're kept
  in Roblox's live settings (ConfigService): add, change or end a code without publishing.
  Each code has a reward and, if wanted, an end date. Used codes are saved per
  player; a few wrong tries in a row means a short wait. Capitals and spaces don't matter.

## 5. Stages

1. Packs for biscuits: done.
2. Codes: done. Studio has test codes (`ShopServer`). Real ones: Creator Hub, Configs, key
   `Codes` (JSON), as described at the top of `ShopServer`.
3. Everything for Robux: done, the eleven products are made and their ids are in
   `ReplicatedStorage.Shop`. Left: one real purchase in the published game. To change a price,
   change it on the Creator Hub and in `Shop` (the shop shows Roblox's price once it's loaded).

## 6. Limits

- Studio only makes test purchases. A real one has to be tried in the published game.
- Products can't be deleted once made, only taken off sale. Name and price can change.
- Our Studio connection may read products but not create them. Either the user makes the eleven
  on the Creator Hub, or allows it in Studio.
- With 30 items, regular players will start seeing duplicates (they pay out biscuits).

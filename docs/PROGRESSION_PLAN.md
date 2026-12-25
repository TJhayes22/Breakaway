# XP, levels, coins, daily tasks and daily rewards

Status: **approved 2026-12-23; answers in §11. Stage 1 built 2026-12-23 (§12), committed.** The currency is called **Biscuits**; "coins" below means biscuits.

## 1. Decided by the user
- Leveling up gives coins.
- Every finished match gives a few coins, a win slightly more. It doesn't matter when you joined the match.
- XP comes from finishing matches, goals and assists, and daily tasks.
- A daily reward: a pack. Streaks make it better.
- Earlier (CHARACTER_PLAN.md §11-13): cosmetics only, never an advantage. Rarities **Uncommon, Rare, Epic, Legendary** (user, 2026-12-23; was Common). Colors: green Uncommon (80, 200, 90), blue Rare (60, 140, 255), purple Epic (170, 85, 245), gold-orange Legendary (255, 165, 40); the exact shades are a first guess. The free starter gear has no rarity. Coins will also be sold for Robux one day, and packs will be sold for coins or Robux.
- **Changed by this plan:** level-ups used to give a free pack and the daily reward used to be coins. Now it's the other way round (Q3 asks whether to keep a pack on some levels).

**In one line:** XP shows how much you've played, coins are what you spend, packs are where new gear comes from.

## 2. The currency
| Name | Look | For | Against |
|---|---|---|---|
| **Biscuits** (recommended) | Golden, puck-shaped, crimped edge, a "B" pressed in | Real hockey slang for the puck. Funny, ours, fits Puddle Creek and its snack bar | New players may not know the slang, but the icon still works |
| **Rink Tokens** | Brass arcade token, notched edge, crossed sticks | Clear at a glance, fits an old community rink | Many games have tokens |
| **Gold Pucks** | A shiny gold puck, side ridges, a star on top | Most obviously hockey | "Get 50 pucks" is confusing in a game with a real puck |

"Coins" stays the word in code, so the name can change without touching saves.

## 3. XP
| For | XP |
|---|---|
| Finishing a match | 100 |
| Winning it | +50 |
| Goal | 20 |
| Assist | 15 |
| Goals and assists together, most per match | 150 |
| Daily tasks (§6) | up to 300 a day |
| Finishing the tutorial, once | 200 (exactly level 2) |

- A typical match is about **160 XP**.
- Goals and assists count right away and you keep them if you leave. The 100, the win bonus and the coins need you there at the end.
- Shootout goals don't count as goals here (they already don't in the stats); the shootout decides who won.

## 4. Levels
- From level n to n+1: **200 XP + 40 more per level, at most 1,000**. There's no last level.
- Every level gives **100 coins**; every 5th gives **250**. From stage 3 on, also a pack (§14).

| Level | Total XP | At 4 matches (about 50 minutes) and all tasks a day |
|---|---|---|
| 2 | 200 | the tutorial, or 1-2 matches |
| 5 | 1,040 | about 1 day |
| 10 | 3,240 | 3-4 days |
| 20 | 10,640 | 11 days |
| 30 | 20,600 | 3 weeks |
| 50 | 40,600 | 6 weeks |

## 5. Coins
| For | Coins |
|---|---|
| Finishing a match | 15 |
| Winning it | 20 instead |
| A level | 100 (250 every 5th) |
| Daily streak (§7) | 0-300 a day |
| A duplicate from a pack | Uncommon 20, Rare 60, Epic 150, Legendary 400 |

**First idea of prices** (the shop gets its own plan): pack 250; Uncommon 150, Rare 400, Epic 1,000, Legendary 2,500. Someone playing 4 matches a day earns around 165 a day from matches and levels, so a pack every day or two, plus the free daily one.

**Joining late:** you get the full amount whenever you joined, as you asked. One guard: **at least 60 seconds on the ice in that match**. Otherwise people could hop between servers and collect wins in the last seconds.

**Other guards:** the server hands out everything; screens only show it. You must have moved in the last minute of the match (no sleeping for coins). Practice rink, tutorial and warm-up give nothing. A match called off because a team emptied gives everyone still there their share of the 100 XP and 15 coins (half the play time = half), if it ran at least 3 minutes. A full payout would let two friends quit every 3 minutes for triple pay.

## 6. Daily tasks
- **3 a day**, one easy, one medium, one hard: **50, 75 and 100 XP**. All three: **+75 XP**.
- Picked per player, the same three all day. New ones at the daily reset. They're paid out by themselves the moment they're done.
- Every task must be doable by any position, and none may make people play worse (no "take 20 shots").

| Easy | Medium | Hard |
|---|---|---|
| Finish a match | Finish 2 matches | Win a match |
| Play for 5 minutes | Get a goal or an assist | Get 3 goals or assists |
| Skate with the puck for 30 seconds | Carry the puck past 3 opponents | Carry the puck past 5 opponents |
| Get 2 shots on target | Get 4 shots on target | Get 6 shots on target |
| Take the puck from an opponent 2 times | ... 5 times | Score 2 goals |
| | Knock down 2 opponents | |

(User, 2026-12-23: puck and shot tasks too, and all fairly easy.) Two alike never come on the same day. None needs teammates, since a 1v1 has none.

## 7. Daily reward and streak
**Come back each day and claim it in the lobby.** You don't have to play first.

| Day | Reward |
|---|---|
| 1 | Daily Pack |
| 2 | Daily Pack + 20 coins |
| 3 | Daily Pack + 30 |
| 4 | Daily Pack + 40 |
| 5 | Daily Pack + 50 |
| 6 | Daily Pack + 60 |
| 7 | **Gold Pack** (Rare or better) + 100 |

Longer streaks improve day 7: **week 2** gives +200 instead of +100, **week 3** +300, **week 4** the Gold Pack holds an **Epic or better**. Then it starts again at week 1.

- **Missing a day:** one missed day a week is forgiven; you go on where you were. Miss more and you're back to day 1. (Losing a 20-day streak to one busy evening makes people quit, not come back.)
- **The day changes at 08:00 UTC** everywhere: midnight in California (1 a.m. in summer), 3 or 4 a.m. in New York, morning in Europe. Tasks change at the same moment.

**What's in a pack** (user, 2026-12-23): **the Daily Pack** can hold biscuits or XP, with cosmetics much rarer in it, and the level packs (§14) can hold biscuits. Every other pack (Gold, regular, and the shop's later) always gives a cosmetic. First idea, one card per pack:

| | Biscuits | XP | Cosmetic |
|---|---|---|---|
| Daily Pack | 55% (25-75) | 33% (50-150) | 12% |
| Gold Pack | - | - | always |

When the card is a cosmetic, its rarity:

| | Uncommon | Rare | Epic | Legendary |
|---|---|---|---|---|
| Daily Pack | 70% | 23% | 6% | 1% |
| Gold Pack | - | 78% | 18% | 4% |
| Gold Pack, week 4 | - | - | 85% | 15% |

**Roblox rules:** daily and level rewards are free, so they aren't paid random items. We show the odds anyway. Once coins can be bought, every pack *sold* for coins counts as one: odds before buying, and not sold to players whose region doesn't allow it (`PolicyService`). That belongs to the shop plan.

**Fewer items needed:** at 12% most daily packs hold no cosmetic, so about 15 items are enough to launch the daily reward. The shop's packs always give a cosmetic, so they need more, roughly 30, before they go on sale. There are 2 stick looks today.

## 8. What players see
- **Lobby, top corner:** your level with its XP bar, and your coins.
- **During a match:** a small "+20 XP" at a goal or assist. Nothing else.
- **After the final score:** a short summary: XP line by line, the bar filling up, coins, a "LEVEL 6!" moment, tasks finished. The final screen is 8 seconds, so it has to fit in that.
- **Lobby button "DAILY":** the 7-day track with CLAIM, and today's 3 tasks. A dot when something's waiting; it opens by itself once a day.
- **Next to your name** on the stats board: your level.

## 9. Building it, each stage tested before the next
1. **Safe saving, XP, levels, coins.** Rewards after matches, the lobby corner, the summary. Playable and useful by itself.
2. **Daily tasks**, with the DAILY window.
3. **Items and packs.** About 15 items with rarities to start, saving what you own, the pack opening, wearing them through CUSTOMIZE.
4. **Daily reward and streak**, which hands out those packs.
5. Then the **shop**, with its own plan (prices, coins, later Robux).

So the daily reward comes after the items: a streak that gives packs you can't open would be a let-down.

## 10. Technical notes
- **Saving has to change first.** `PlayerProfile` now writes the whole save from memory. Players hop servers all the time here (tutorial, practice, switch server), so an old server could overwrite what a new one just saved. For names and sticks that's harmless; for coins it isn't. Instead, each change is applied to what's stored at that moment ("add 20 coins", "claim today's reward if not claimed yet") inside `UpdateAsync`. That also stops claiming twice from two servers.
- **When it saves:** at the end of a match, on a claim, on a level-up, and when leaving or switching servers. If a save fails, the change is kept and tried again.
- **If your save didn't load:** you see "Progress unavailable" instead of level 1 with 0 coins.
- **New on the server:** `Rewards` (what a match gives, called by `MatchServer`), `Progress` (XP, levels, coins), later `DailyTasks` and `DailyReward`. All numbers in `Config.Progress`.
- **Private data:** all in the existing `User_<id>` key, so Roblox's deletion requests keep working.
- **Studio** can't load saves, so there a stand-in save in memory is used for testing.
- **Limits:** friends can still trade goals in a public 1v1. The 150 XP cap keeps that from paying off much. We can count how coins are earned and spent with Roblox's economy analytics.

## 11. Answers (2026-12-23)
- **Q1:** Biscuits.
- **Q2:** yes, at least 60 seconds on the ice for the match reward.
- **Q3:** replaced by a pack at every level (§14).
- **Q4:** yes for now, one missed day a week is forgiven.
- **Q5:** the daily reward waits for the packs. The Daily Pack can hold biscuits, XP or, rarely, a cosmetic; Level packs can hold biscuits too (§14); all other packs always give a cosmetic (§7).

All numbers are first guesses, in one place, easy to change after playtests.

## 12. Stage 1 as built (2026-12-23)
- `Levels` (shared), `PlayerProfile` (safe saving), `Rewards` (called by `MatchServer` and `Tutorial`), `ProgressHud` (client), `Ui.biscuit`, `Config.Progress`. The level shows on the stats board. The lobby bar sits top center.
- The 60 seconds start over when you change teams, so nobody switches to the winners at the end.
- Studio always uses a pretend save that lasts one playtest. `ServerStorage.TestProfile` and the workspace attribute `DevSaveFail` are for tests.
- **When publishing:** restart the servers. One still running the older version writes whole saves without XP and biscuits.
- **Not tested yet:** real saves on the published game, moving between servers with XP, two or more real players.

## 13. Stage 2 as built (2026-12-23)
- `DailyTasks` (the list and who gets what), `PuckWatch` (follows the puck in `MatchServer`'s step hook, read only, 0.003 ms a step), `DailyScreen`; progress is saved by `PlayerProfile.progress` and reported by `Rewards`. DAILY button beside the lobby bar.
- A **shot on target** is a goal, or a puck that was going in and the goalie stopped. **Past an opponent**: they're in front of you, then behind, while you keep the puck; the same opponent counts again after 3 s. **Taking the puck**: you hold it 0.4 s, within 3 s of an opponent having it. A **knockdown** goes to the closest opponent.
- Only matches count, not practice or warm-up. Roblox allows 50 letters in a text attribute, so task ids stay short.
- **Testing in Studio:** workspace attribute `DevDayOffset` = 1, 2, ... gives other days' tasks.
- **Not tested yet:** real play by hand (whether puck tasks count the way it feels), several real players, real saves.

## 14. A pack at every level (user OK, 2026-12-23; comes with stage 3)
On top of the biscuits a level gives. Weak at first, better later:

| Level | Pack | Inside |
|---|---|---|
| 2 | Rookie Pack | Always a cosmetic, any of them by the usual odds |
| Other levels up to 19 | Rookie Pack | 75% biscuits, 25% cosmetic, mostly Uncommon |
| Other levels from 21 | Pro Pack | 60% biscuits, 40% cosmetic, better odds for Rare and up |
| 5, 15, 25... | Regular pack | Always a cosmetic |
| 10, 20, 30... | Gold Pack | Always Rare or better |

No XP in level packs. About 8 cosmetics by level 20. What the cosmetics are: COSMETICS_PLAN.md.

## 15. Stage 3, part 1 as built: owning items (2026-12-23)
Stage 3 comes in three parts: **owning** (this one), **packs** (the odds of §14), then the **opening screen**, whose look the user sees first.

- `Items` (shared) lists everything that can be owned: 16 so far, 6 Uncommon, 5 Rare, 3 Epic, 2 Legendary (each cosmetic's `rarity`). No rarity = free for everyone.
- What you own is saved in `PlayerProfile` (`owned`, with the time you got it) and goes through the same safe batches as biscuits: a save that has to be repeated can't pay twice. `PlayerProfile.give` adds an item; a duplicate pays 20 / 60 / 150 / 400 biscuits.
- The server checks ownership when you save your look and again when you join. An item you wear but don't own isn't shown.
- Customize: free ones first, then by rarity, with a lock on what you don't own. You can look at locked ones, but SAVE is off.
- **Testing in Studio:** F6 gives you every item for that playtest. `TestProfile("Give", player, "stick_galaxy")` gives one.
- The items stay Studio only until packs hand them out.
- **Not tested yet:** real saves on the published game, joining with something saved that you don't own, a save that didn't load.

## 16. Stage 3, part 2 as built: packs (2026-12-23)
- `Packs` (shared) has the packs, their odds and which level gives which; `PackServer` opens them; unopened ones are saved in `PlayerProfile` (`packs`). Levels reached before packs existed count too: those packs are waiting.
- Odds that weren't set in §14 (first guesses):

| Pack | Biscuits | Uncommon | Rare | Epic | Legendary |
|---|---|---|---|---|---|
| Rookie, level 2 | - | 70% | 23% | 6% | 1% |
| Rookie | 75% (25-75) | 82% | 15% | 2.5% | 0.5% |
| Pro | 60% (50-125) | 55% | 32% | 11% | 2% |
| Puddle Creek (the "regular" pack) | - | 70% | 23% | 6% | 1% |
| Gold | - | - | 78% | 18% | 4% |

The rarity columns apply when it isn't biscuits.
- The server decides and pays before the opening plays, so leaving halfway loses nothing.

## 17. Stage 3, part 3 as built: the opening (2026-12-24)
- The idea (user OK): the pack is frozen in a block at center ice, each click fires a puck at it. Every pack takes 4 hits (since 2026-12-24; was 3 to 5 by rarity). The cracks start at the pack's lowest rarity and can step up on any later hit, with the rarity's name; after the last hit the ice holds the item's own color for 0.55 s. Biscuits and XP stay white. Then the ice shatters, the pack tears open and the item floats in front of turning rays.
- Every pack has its own look (`PackArt`): First red, white and blue; Rookie steel blue; Puddle Creek a sunset over the creek; Pro black with a red slash; Gold foil.
- `PackScreen` is the menu (PACKS button in the lobby, odds shown for each pack, SKIP, WEAR IT, NEXT PACK), `PackStage` the 3D scene, `PackSounds` the sounds, `PreviewSkater` the skater or stick on display (Customize uses it too).
- A ViewportFrame isn't drawn on a SurfaceGui in the world: the card's SurfaceGui is in PlayerGui with the card as Adornee.
- Studio only: P gives one of every pack; the workspace attribute `DevPackRoll` (server) picks what's inside.
- **Live from the next publish (2026-12-24):** the 16 items lost `unreleased`. The user published v289 without them first and checked real saves (solo): fine. `unreleased` stays for future items that aren't ready.
- **Not tested yet:** opening packs in the published game, phones, controllers.

## 18. Stage 4 as built: daily reward and streak (2026-12-24)
- As planned in §7. `DailyReward` (shared) has the rules, `PlayerProfile.claim` pays and saves (`streak`), `PackServer` takes the claim, `DailyScreen` shows it above the tasks. The numbers are in `Config.Progress` and `Packs`.
- Two new packs with their own look: **Daily** (orange, a calendar page) and **Epic Gold** (purple and gold, day 7 of week 4). Packs can now hold XP; a level reached that way gives its pack too.
- Week 4's day 7 gives +300 biscuits as well (§7 left that open). After four weeks the rewards start over at week 1, and the count of days goes on.
- The window opens by itself once a day in the lobby while there's something to claim, after the tutorial question for new players. DAILY has a red "!" until it's claimed. After claiming, the button opens the pack.
- Claims go through the same safe batches: claiming twice, or on two servers, pays once.
- **Testing in Studio:** the workspace attribute `DevDayOffset` (server) = 1, 2, ... is a later day; `DevPackRoll` can be "xp".
- **Not tested yet:** the user's own test, real saves of the streak, a real day change while playing, phones.

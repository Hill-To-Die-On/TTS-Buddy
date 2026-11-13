# The Imperial Assault campaign layer

Written 12 November 2026. Pure Lua 5.2 (no Tabletop Simulator calls), tested in Fengari through `src/run-lua.js`. It keeps the campaign record and runs the stage between missions as legal choices, so a person, Buddy or a desktop assistant can make every campaign choice and none can make an illegal one. The rules come from the Rules Reference Guide and the FAQ in The User's library, in our own words.

Load order (`files.json`): `missions/campaign.lua`, `missions/core-campaign.lua`, `campaign/cards.lua`, `campaign/record.lua`, `campaign/upgrades.lua`.

## Files

| File | What it holds |
| --- | --- |
| `cards.lua` | `IACampaignCards.core`: the Core Box cards the campaign needs, as ids, names, numbers and a one-line summary in our own words. The Item decks by tier with their credit cost, the Supply deck, the Reward cards, the six heroes' class decks and the three Imperial class decks with their XP costs, the six Core agenda sets with their influence costs and types (and, apart, the Darth Vader pack's set, which the mod files with them), and the side mission cards (whose hero, which ally, which reward). What a card does in play belongs to `tactics/`. Read from the Workshop mod's cached card sheets and, for the heroes' class decks, from cards.boardwars.eu; the crops are in The User's library (`TTS Buddy\cards`). |
| `record.lua` | The record, starting a campaign, choosing a mission, applying a mission's result, the checker, the Rebel view and JSON. |
| `upgrades.lua` | The Rebel and Imperial upgrade stages as legal choices, and `choices` / `choose` for any step. |

Tests: `test/ia-campaign-record.lua` (the rules, on a made-up card set in `test/ia-campaign-fixture.lua`), `test/ia-campaign-cards.lua` (the real card data), `test/ia-campaign-run.lua` (60 whole campaigns with the real cards), `test/ia-campaign-format.lua` (every ending of every Core mission, as the mission tracker hands it back, applied to a record), and `test/ia-campaign.test.js` (saving in game memory).

## Ids

Card ids are camelCase and unique across `cards.lua`, like the unit keys in `IATactics.UNITS`. Hero ids are the `IATactics.UNITS` keys: `fenn`, `gaarkhan`, `diala`, `jyn`, `gideon`, `mak`. Allies are `IATactics.UNITS` keys too (`luke`, `han`, `chewbacca`, `rebelSaboteur`, `rebelTrooper`), as the missions' `ally` effects name them. Missions keep the kebab-case ids of `core-campaign.lua`. A card that is in two tiers carries its tier: `combatCoat` (tier 1) and `combatCoat2`.

## The record

Plain data: strings, numbers, booleans, lists and string-keyed maps, so it saves as JSON (`IACampaign.isPlain`, `IACampaign.toJSON`). It carries its own random state, so a saved campaign carries on the same way.

| Field | What it holds |
| --- | --- |
| `schema`, `campaign` | 1, and the campaign's id (`core`). |
| `stage`, `part`, `step` | Where the campaign log stands: the stage's index in `IACampaigns.core.stages`, how far through it (`mission`, `rebelUpgrade`, `imperialUpgrade`, `next`), and what happens now (`mission` to choose one, `playing`, `rebelUpgrade`, `imperialUpgrade`, `finished`). |
| `current` | The mission being played: `mission`, `threatLevel`, `forced`, `stage`. |
| `story`, `forced` | The active story mission, and forced missions waiting, in order. |
| `heroes` | `{id, xp, items, classCards, rewards}` for each hero, in seat order. |
| `credits`, `influence`, `allies` | Shared by the heroes; the Imperial player's influence; the allies the Rebels have gained. |
| `imperial` | `class`, `xp`, `classCards`, `agendaDeck`, `agendaHand` (kept secret), `agendaInPlay` (ongoing), `villains`, `rewards`. |
| `sideDeck`, `activeSide` | The side mission deck (hidden, in order) and the active side missions. |
| `itemDecks` | The three Item decks, tier 1 to 3, as card ids. |
| `upgrade` | The upgrade stage under way: `side`, `phase`, and the cards drawn. |
| `played` | `{mission, kind, winner, facts, threatLevel, stage, forced}` for each mission played. |
| `winner` | After the finale: whoever won it won the campaign. |

`IACampaign.rebelView(r)` leaves out what the Rebels may not know: the agenda deck and hand (only how many), the agenda cards drawn, the side mission deck and the Item decks (only how many; no one may look through a deck) and the random state. Purchased class cards, XP, rewards and influence are open information under the Rules Reference Guide, the Empire's included, so they stay.

The saved campaign file holds the Empire's secrets (the agenda hand and deck, the side mission deck) in plain text on the player's PC, so it works on trust.

## Functions

- `IACampaign.start(c, cards, {heroes, imperialClass, green, agendaSets, seed, startRewards})`: a new record, or nil and why.
- `IACampaign.choices(c, cards, r)` and `IACampaign.choose(c, cards, r, choice)`: the legal choices now and applying one (its `id` or the table). Each step also has its own pair: `missionChoices` / `chooseMission`, `rebelChoices` / `rebelChoose`, `imperialChoices` / `imperialChoose`.
- `IACampaign.applyResult(c, cards, r, result)`: `{mission, winner, facts, crates, effects, counters}`. The mission format (`missions/FORMAT.md`) is the contract: the effects are the ending's and the mission's rewards as the tracker hands them back, filtered by `IACampaign.CAMPAIGN_EFFECTS`: `missionCard`, `forcedMission`, `credits`, `influence`, `xp` (`each`, `heroes`, `imperial`), `rewardCard` (the card's printed name or id; `hero`, or `to='imperial'`), `ally` (`ally`), `villain` (`villain`) and `winCampaign` (`side`, a finale only, agreeing with the winner). The older forms are still taken (`reward` with `side='imperial'`, `forced`, `unit=`). An amount may be counted (`{counter=, per=, times=, of=}`), which needs `counters`, the tracker's counters at the end; a reward card the Rebels give to a hero of their choice (`choice='rebel'`) needs their pick in the effect's `hero`. Either is refused without them, saying why. `winner` may be `'none'` for a scored side mission. The next story mission comes from `IACampaign.next`; a `missionCard` that disagrees with it is refused, as a contradiction to raise. A refused result leaves the record unchanged.
- `IACampaign.checkRecord(c, cards, r)`: every number, id and step checked against the campaign and its cards.
- `IACampaign.playAgenda(r, id)`: a secret agenda card played from the Imperial hand and discarded.

## The rules it follows

**Starting.** Two to four heroes. Each takes every card in their class deck without a cost; an item among them is the starting item. In a two-hero game each hero claims a Legendary reward, in a three-hero game a Heroic one. The Imperial player takes the class's basic card and builds the agenda deck from six sets, each within the campaign's time period. The side mission deck is the red mission of each hero in play, four green chosen by the heroes (never two that reward the same ally), and four grey at random, kept hidden.

**After a mission.** The mission's effects, then 50 credits a crate. After the introduction two side missions are drawn and become active; after a side mission that is not an agenda mission, one more. A story mission names the next one through `IACampaign.next`.

**Rebel upgrade stage.** Class cards first, with each hero's own XP. Then six Item cards are drawn from each tier deck the log lists. Before buying, the heroes may sell items for half the cost rounded up to the nearest 25, or 50 for an item without a cost; a sold card goes back to the box. Reward cards are never sold. A bought item goes to the hero of the Rebels' choice; unbought cards go back into their deck. A class card with `extraItemDraw` (Smuggler's Luck) draws that many more: from the only deck listed, or, with two, from the deck the Rebels choose after seeing the draw, as the FAQ says.

**Imperial upgrade stage.** Class cards first, with the Imperial XP. Then four agenda cards are drawn in secret and may be bought with influence. A side mission agenda (Means of Production, Breaking Point) becomes an active side mission, a forced one (Impounded, Wanted) queues its mission, an ongoing one stays in play, one kept secret goes to the Imperial hand, and the rest are resolved at once. Unbought cards are shuffled back unseen.

**The next mission.** The log says what kind: the introduction, the active story mission, a finale, or any active side mission. A forced mission comes first whenever one waits, at the threat level of the mission before it.

## Readings

These follow the Rules Reference Guide where it is plain; where it leaves a gap, this is the reading taken.
1. A forced mission named by a story mission's outcome (Captured, after losing Incoming or Drawn In) is played straight after that mission, before its upgrade stages, which still follow. The guide says no upgrade stages are resolved before a forced mission and that the campaign then carries on from the next available stage.
2. A forced mission bought as an agenda card is played when the Imperial upgrade stage ends, before the next stage of the log, not in the middle of the purchases.
3. Selling is allowed until the first item is bought in that stage ("immediately before purchasing").
4. A starting item from a class deck has no credit cost, so it sells for 50. Class cards bought with XP are never sold.
5. XP given `each` goes to every hero and to the Imperial player, as the FAQ says for "each player".
6. A forced mission is queued once per result. When the campaign structure forces it (`core-campaign.lua`: Incoming and Drawn In force Captured when the Empire wins) and the mission's own ending also lists `forcedMission` for it, that is one forcing, recorded from the campaign structure. A forced mission only an effect names is queued too.
7. A scored side mission with no winner (Generous Donations) gives its rewards as scored and then goes on as any side mission does: it leaves the active missions, another is drawn, and the upgrade stages follow.

## Open

- Trading items between heroes happens at mission setup, so it is not a choice here.
- The extra side mission on the separate log sheet (`core-campaign.lua`, `logNote`) is still not settled.

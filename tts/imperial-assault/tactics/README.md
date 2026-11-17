# Imperial Assault tactics

The tactical rules for Imperial Assault: movement, line of sight, counting spaces, attacks, conditions, card abilities, activations and rounds, placing, deploying and reinforcing, attribute tests, and the list of legal choices. Pure Lua with no Tabletop Simulator calls, Lua 5.2 compatible, like the Flamme Rouge and Horrified rules. The rules decide what is legal and what happens; a player (Buddy or a person) only chooses from `IATactics.legal(state)`, and `IATactics.chooser(state)` says whose choice it is.

**Trust: checked against the books.** Settled on 12 November 2026 against The User's copies of the Rules Reference Guide and the official FAQ, with the condition cards printed in the Learn to Play and Return to Hoth books and the Hidden and Bleeding cards read on cards.boardwars.eu, in our own words (the extracted text is kept in The User's library, `TTS Buddy/rules-text`, never in Git). The dice faces come from the mod's own dice table and the unit numbers from the cards (below). `../rules-coverage.md` gives every rule its source and test.

Missions are not here. When to deploy, objectives, briefings and win conditions belong to the mission script, which calls `deploy`, `reinforce`, `place` and `test`, hooks the end of each round, and reads what happened from `state.log`.

## Files

Load in this order (also in `files.json`): the map loader `../maps/map.lua`, then `dice.lua`, `units.lua`, `map.lua`, `sight.lua`, `rules.lua`. They add to one global table, `IATactics`.

| File | What it holds |
|---|---|
| `dice.lua` | The six dice as data (the mod's faces), rolling from a supplied random function, adding up a roll |
| `units.lua` | Deployment cards and heroes as data |
| `map.lua` | The adapter from Buddy's map format, edges and doors, the corner rule, legal steps, movement, Massive pushing |
| `sight.lua` | Line of sight, adjacency, counting spaces |
| `rules.lua` | The state, activations, the attack steps, conditions, abilities, damage, rounds, placing, deploying, reinforcing, attribute tests, legal choices, the state check |

Tests, all Lua suites run with Fengari:

| Suite | Marker | Covers |
|---|---|---|
| `test/ia-tactics.lua` | `Imperial Assault tactics tests passed` | the map adapter, movement, units, activations, rounds, interacting, legal choices |
| `test/ia-tactics-sight.lua` | `Imperial Assault line of sight tests passed` | line of sight, adjacency and counting, against the guide's appendix examples |
| `test/ia-tactics-attack.lua` | `Imperial Assault attack tests passed` | dice, attacks, surges, conditions, damage, wounding |
| `test/ia-tactics-coverage.lua` | `Imperial Assault rules coverage tests passed` | one test for each rule id in `../rules-coverage.md`, on its own position, mostly on the training yard |
| `test/ia-tactics-abilities.lua` | `Imperial Assault ability tests passed` | rerolls, Cleave, card abilities, Self-Destruct, attribute tests, Massive pushing, large targets |
| `test/ia-tactics-aftermath.lua` | `Imperial Assault Aftermath tests passed` | Aftermath's real grid: the Storage Room shelf (a blocking edge) against moving, sight, counting and adjacency; the two-square door as the only way indoors; a door locked to one side; attacking terminals and doors; ten seeded playthroughs of the mission to an ending its tracker declares, checked after every choice, with both a Rebel and an Imperial win (about 30 seconds) |
| `test/ia-tactics-roster.lua` | `Imperial Assault roster tests passed` | the abilities of the rest of the Core roster (Imperial units, allies, Gideon, Jyn and Mak), each on its own position, then two seeded battles of the whole roster with random legal choices, checked after every choice (about 30 seconds) |
| `test/ia-tactics-mission-support.lua` | `Imperial Assault mission support tests passed` | what the Core missions need beyond the units: access for one named figure or a token carrier, carried tokens dropped on defeat, fixed-block objects, defence dice per adjacent figure, a bonus against one target, interior spaces and Massive |
| `test/ia-tactics-classes.lua` | `Imperial Assault class card tests passed` | all 75 class cards (six hero decks, Military Might, Technological Superiority, Subversive Tactics), each on its own position, then two seeded battles with every card in play (about 25 seconds) |
| `test/ia-tactics-mission-rules.lua` | `Imperial Assault mission rules tests passed` | incapacitated figures, figures that act after others, doors and terminals an attribute test opens, openAllDoors |
| `test/ia-units.lua` | `Imperial Assault unit card tests passed` | every unit number against its card; recovering damage, printed accuracy and block, Bleed on every attack, Assault, Awkward |
| `test/ia-tactics-skirmish.lua` | `10 seeded Imperial Assault skirmishes passed` | ten seeded skirmishes to the end with random legal choices (about 45 seconds) |

## The grid format

Maps are written in **Buddy's map format, `../maps/FORMAT.md`**, and read through its loader `IAMap`. `IATactics.buildMap` is a thin adapter: it takes a definition as given to `IAMap.define` (only `rows` is required) and builds the rules' own map. `IATactics.new{map=IAMap.maps['training-yard'], ...}` works as it is.

Three additions this engine asked for are in FORMAT.md and checked by `IAMap.validate`:
- `impassable = {'9,6 S', '10,6 S'}`: impassable edges, such as a railing or a ledge. They stop movement but not sight, and the squares stay adjacent.
- `blocked = {'6,3 S'}`: blocking edges, blocking terrain along one edge of a space (Aftermath's Storage Room shelf). They act as walls for movement, sight, counting spaces and adjacency, except that Mobile and Massive figures may move across them.
- A door's `at` may be a list, `{'5,2 S', '6,2 S'}`, for a door wider than one square.

How the rules read a map:
- Squares are `(x, y)` from `(1, 1)` at the north-west. Corners are `(x, y)` from `(0, 0)`; square `(x, y)` spans corners `(x-1, y-1)` to `(x, y)`. Sight lines run between corners.
- A wall, a closed door or the map edge stops movement, adjacency, counting and sight. A blocking edge does too, but Mobile and Massive figures may move across it. An impassable edge stops movement only. At a corner, blocking edges count as obstacles just as walls do.
- Terminals, crates, mission tokens and objectives can be interacted with from their own square or next to it. By the guide no object but a door blocks movement or sight; a point with `blocks=true` is honoured as the map's (or mission's) own rule, so no figure may enter its square. Entrances and deployment points are kept for deploying.
- Figures stand on an anchor square (their north-west square) with a footprint `w` by `h`. Position keys are `'x,y'` for small figures and `'x,y:wxh'` otherwise.

## Using it

```lua
local s = IATactics.new{map=IAMap.maps['training-yard'], mode='campaign', threat=0, threatLevel=3, groups={
  {id='fenn', side='rebel', unit='fenn', figures={{id='fenn', at={1,4}}}},
}}
IATactics.deploy(s, {id='troopers', unit='stormtrooper', point='green'})
local choices = IATactics.legal(s)                         -- each has a type, its parameters and a key
local who = IATactics.chooser(s)                           -- 'rebel' or 'imperial'
IATactics.act(s, choices[1], {random=myRandom, endOfRound=missionEndOfRound})
assert(IATactics.check(s) == nil)                          -- nil means the state is legal
```

Choice types: `activate`, `move`, `spend`, `strain`, `attack` (with `space` for a large target, and `with`/`remove` for Precise Strike), `reroll`, `surges`, `cleave`, `interact`, `rest`, `recover`, `special` (with `target` or `to`), `ordered`, `followAttack` (the attack in a Charge or Pounce), `endOfRound` (Self-Destruct), `end`; described at the top of `rules.lua`. Also: `reach`, `sight`, `distance`, `adjacent`, `targets`, `attackChoices`, `place`, `deploy`, `reinforce`, `test`, `heroesDown`, `addGroup`, `point`, `copy`, `lastSide`, `chooser`. `random(n)` returns 1 to n. `endOfRound(s, round)` runs during the status phase, after threat rises and cards are readied, for the deploy-and-reinforce step and the mission's end-of-round rules; the Imperial player's end-of-round abilities come after it. `s.allow` lists the tokens Imperial figures may interact with in a campaign (`true`) and the doors a mission locks (`false`, to everyone); a table keyed by side, `{imperial=false}`, settles it for that side only, as in Aftermath's rule that Imperial figures can't open doors. `{figures={han=true}}` keeps a door or token to the figures named, and `{carrier='keycard'}` to whichever figure carries that token; everyone else is shut out.

Carried tokens: `carry(s, figure, token)` and `drop(s, figure, token)` (logged as `carried` and `dropped`, with the square); `carried(f)` lists them; a figure that is defeated or withdraws drops what it carries. Mission bonuses: `addBonus(s, {id, target=, side=, attacker=, damage=, accuracy=, surge=, pierce=})` adds to attacks that match until `removeBonus(s, id)`.

Interior spaces: a map may list `interior = {'x,y', ...}` (proposed for `../maps/FORMAT.md`); in a campaign a Massive figure cannot enter those squares.

Objects a mission lets figures attack (Attacking Objects): `addObject(s, {id, kind, at={x,y} or door=doorId, health, defence, by='rebel', blockBeside={side='imperial', amount=1}, block=n, defencePer={side='rebel', die='black'}})`; `block` is a fixed block (with `defence={}` for none rolled) and `defencePer` adds a die for each adjacent figure of that side. A terminal stands on its square; a door stands on the squares beside it and can be attacked only from one of them (or beside one, with Reach). Melee attacks reach an object beside or under the attacker, ranged ones need sight and at least 1 accuracy. Conditions don't apply to objects. `thing(s, id)` returns a figure or an object. A destroyed object logs `destroyed`, and a destroyed door opens and logs `doorOpened` (cause `destroyed`), so a mission tracker hears both.

## Rules covered by passing tests

Every rule id in `../rules-coverage.md` has a test in `test/ia-tactics-coverage.lua` (the keywords and card abilities in its section 11 in `test/ia-tactics-abilities.lua`, K10 to K13 in `test/ia-tactics-roster.lua`), except S1 to S4, the mission layer's. Beyond the list, the other suites cover:
- **Movement**: hostile figures costing 1 more to enter and nothing for being next to them; walls, closed doors, impassable edges; diagonals past single walls and squares but not their intersections; Mobile and Massive; large figures sliding and turning.
- **Line of sight**: the guide's appendix examples 2 to 17 as small positions; lines crossing a wall, along it, past its end, from and to corners in its middle; lines between figures; round the inside corner of an L-shaped room; large targets by square; Massive figures; the quick wall test checked against the general one in 9,280 cases.
- **Attacks**: every affordable set of surge abilities, costs over 1, pierce from the weapon and from surges, Blast, Cleave, rerolls, defensive abilities, conditions only with damage, Recover on a miss.
- **Blocking edges and objects**: on Aftermath's real grid, in `test/ia-tactics-aftermath.lua`.
- **Legal choices**: every offered choice accepted and leaving a legal state, keys all different, illegal choices refused without changing anything; ten seeded skirmishes on two maps, random and aggressive, light and heavy, checked after every choice, with a seed replaying exactly.

## Rulings, from the Rules Reference Guide and the FAQ

Each of the readings that were open is now settled (12 November 2026). **Changed** means the engine and its tests changed to match the books; **kept** means the books agree with what the engine did. Entry names are the guide's.

1. **Hostile figures and movement. Kept** (Movement). Entering a hostile figure's square costs 1 more; no figure ends on another; being next to one costs nothing.
2. **Diagonals. Changed** (Movement, Adjacent, appendix II examples 1 to 5). A diagonal step may pass the end of a single wall or the corner of a single blocked or impassable square; it is refused only through a diagonal intersection: obstacles on both sides of it. The first draft refused any wall touching the corner and any blocked square beside it; the switch for that is gone.
3. **Impassable terrain. Kept** (Impassible Terrain, Counting Spaces). It stops movement but not sight, and counting spaces passes over it.
4. **Counting spaces. Changed** (Counting Spaces). As many movement points as a figure would need, figures, difficult and impassable terrain costing nothing extra; never through walls, doors or blocking terrain, nor diagonally through their intersections (so past the end of one wall it may go diagonally).
5. **Lines touching figures. Changed** (Line of Sight, examples 9, 11, 14 and 17). A line may run along or touch figures and blocked squares; only entering one blocks. At a corner, figures never combine to block (a figure and a wall, or two figures, diagonally). The rule that two lines may not overlap (example 4) keeps a figure straight between two others blocking.
6. **Lines touching walls. Changed** (Line of Sight, Walls, examples 6, 8 and 10). A line may run along a wall and pass the end of one; it is blocked by crossing through the middle of a wall's edge, or by passing a corner where walls and blocking terrain meet it from both sides. At a line's own ends the same test is made on the bend from its square: a line from a corner in the middle of a wall may run along it or away on its own side, not over to the far side, and a line reaches a corner in the middle of a wall only from the target's side (example 3). The first draft blocked any line that touched a wall.
7. **The two target corners. Changed back** (Line of Sight: "two adjacent corners"). They must share an edge of the target square; the Learn to Play's any-two-corners reading is behind `IATactics.RULES.sightCornersShareEdge = false`.
8. **Two-way sight. Settled: it isn't** (Line of Sight, examples 2 and 3). On the yard 5 of 91 sampled pairs see one way only; the test pins them.
9. **Adjacency. Changed** (Adjacent; FAQ). Spaces sharing an edge or corner, unless the edge is a wall, blocking terrain or a door, or the corner is a diagonal intersection of walls and blocking terrain. Adjacent figures always see each other; figures either side of a wall's end see each other but aren't adjacent (example 6).
10. **Reach. Kept** (Reach): needs line of sight, up to 2 spaces, no accuracy. The FAQ adds objects.
11. **Stunned. Changed** (its card, in the Learn to Play): no attacks, and no leaving its square of its own accord; an action discards it. Other actions are allowed; an ordered stunned figure may only stay.
12. **Bleeding. Confirmed, tightened** (the Bleeding card, Core Set, read on cards.boardwars.eu): in the figure's own activation, after each action but the discard, 1 strain (damage past endurance or with none). The discard is a special action, so once an activation; an ordered move or attack in another figure's activation costs nothing.
13. **Weakened. Changed** (its card, in Return to Hoth; FAQ for timing): 1 fewer surge attacking, 1 fewer evade (not block) defending, applied before the defender's own abilities; discarded at the end of the figure's own activation, not by an action.
14. **Hidden. Confirmed** (the Hidden card, The Bespin Gambit, read on cards.boardwars.eu): 2 less accuracy against it, a surge on its own attack, gone after it attacks.
15. **What needs damage. Changed in part** (Conditions, Focus, Miss, Recover). Conditions, Blast and Cleave need the target to suffer damage, Focus included (a beneficial condition, applied to the attacker); Recover (strain or damage) works even on a miss.
16. **Blast. Kept, refined** (Blast, Large Figures): every figure next to the targeted square, friend or foe, not reduced by block; for a large target, never the target itself.
17. **Heroes recovering strain. Kept** (Surges): a hero may spend 1 surge to recover 1 strain, once an attack.
18. **Repeating actions. Changed** (Actions): the same action twice, except that a figure with a deployment card attacks with one action only (Assault aside), and **each special action is once an activation** (the Learn to Play draft let them repeat).
19. **Wounded heroes. Kept** (Wounded, Withdraw): damage discarded, strain past the wounded endurance discarded; withdrawn heroes never activate again. Conditions are not mentioned, so they stay.
20. **Two activations. Kept** (Activation, Exhaust): a hero's second activation waits until every hero has had a first.
21. **Large figures. Kept** (Large Figures): no diagonal moves; a quarter turn for 1 point keeping at least half the squares; extra costs once a point; attacks target one of their squares, used for sight, counting and Blast (changed: the first draft used the whole figure).
22. **Massive. Changed** (Massive; FAQ). Like Mobile for costs and terrain, and it may stop in blocking and impassable terrain and on other figures, which are pushed to the closest empty squares (friends first); then it moves no more that activation. It never enters another Massive figure's square or crosses a wall. Figures don't block sight to or from it. It can't enter interior spaces in a campaign: squares a map lists under `interior`. **Mobile** may stop in blocking and impassable terrain too (changed).
23. **Interacting. Kept, defaults ours** (Interact, Doors, Crate Tokens). Any figure may interact; missions restrict it. A door opens from a square sharing an edge with it; locked doors only as the mission says. Crates are for heroes in a campaign. Our campaign default keeps tokens to the Rebels (`s.allow` opens one to Imperial figures). In a skirmish anyone may interact.
24. **Blocking terminals. Settled** (Terminal Tokens, Objects): terminals never block movement or sight, and figures may stand on them. `blocks=true` remains for objects a mission says block.
25. **Deploying. Changed** (Deployment, Reinforce, Threat). A deployed card goes on the table ready, so a group deployed during a round may activate in it. Figures go in and as close as possible to the point. Reinforcing needs another figure of the group on the map. Threat stays between 0 and 20, and a skirmish has none (changed: threat rose in a skirmish).
26. **The Imperial Officer's order. Kept, extended** (its card; FAQ errata). In a campaign another friendly figure within 2 spaces may interrupt to move; in a skirmish it gains 2 movement points (now built); Executive Order may make it attack instead (now built), outside its activation.

Built from what the guide defines (each test-first, in `test/ia-tactics-abilities.lua`): rerolls (Squad Training, Targeting Computer, Cower, Foresight), Cleave, attribute tests, Sentinel, Vengeance, Last Stand, Cunning, Rage, Havoc Shot, Precise Strike, Charge, Pounce, Executive Order's attack, the skirmish Order, Self-Destruct, Tripod, Non-Sentient, Lone Wolf, Massive pushing.

The rest of the Core roster's abilities (each test-first, in `test/ia-tactics-roster.lua`, which ends with seeded battles of the whole roster): printed evade and Cleave on every attack; Scattergun and ACP Scattergun, Relentless, Aim, Distracting, Protector (sharing Sentinel's once an attack); Inspiring, Overload, Priority Target, Covert, Disabling Shot and Ambush; Arsenal and Epic Arsenal (the attack pool chosen with the attack, as `pool`); the special actions Force Choke, Brutality, Get Into Position (both actions), Saber Strike, Slam (with a push), Command and General's Orders (`target2`); and the interrupts Executor, Forward Vengeance's move, Return Fire, Quick Draw and Opportunist. Interrupts queue in `s.queue` and become the pending choice, for their owner's side, once the choice under way is made; abilities limited to once a round count uses in `s.uses`. A hero's healthy-side abilities (`healthy=true`) stop working once it is wounded.

Simplified, for now: a Massive figure's pushed victims go to the nearest square (ties north then west), and Last Stand focuses the first figure of the group, where the guide lets a player choose; Charge moves with movement points equal to speed. An interrupt that triggers during an attack (Executor, Forward Vengeance) resolves once that attack is over rather than in the middle of it; "move 1 space" and "move up to 2 spaces" are 1 and 2 movement points; Overload offers each card surge twice, and two Blasts don't add up. Not covered yet: command cards, agenda cards, items and supply cards, and hazardous terrain. Interior spaces work once maps list them.

## Mission rules for the runner

Three mission rules need the tactics underneath; the runner passes each rule as `missions/*.lua` writes it (add when the
rule is switched on, remove by its `id` when it is switched off).

- **Incapacitated figures** (Rules Reference, Incapacitated; Captured, Drawn In, Target of Opportunity, Wanted):
  `addIncapacitation(s, rule)` with the mission's `incapacitate` rule (`who`: `'hero'`/`'heroes'` for a hero who would
  withdraw, or a list of figure ids for figures that would be defeated; `actions`: a number, or a list such as `{'move'}`;
  `only='move'`), `removeIncapacitation(s, id)`. From then on such a figure is incapacitated instead (logged
  `incapacitated`): it stays on the map under its player, discards its conditions and takes no more, cannot suffer
  damage or be targeted, does not block sight or cost extra to move through, and no figure ends a move in its space (a
  Massive one may push it). It activates as usual with that many actions, and with `only='move'` (or `{'move'}`) may
  only move (spending its movement points and strain for more). `incapacitate(s, id, rule)` does it directly;
  `endIncapacitation(s, id)` ends it when the mission says so.
- **Figures that act after others** (Breaking Point, Desperate Hour, Last Stand): `addActsAfter(s, rule)` with the
  mission's `actsAfter` rule (`figure`: a unit, group or figure id; `after`: `'hero'` or `'imperial-group'`; `actions`, 1
  if left out), `removeActsAfter(s, id)`. The figure's group is never ready, so it never activates as usual and the
  round ends without it. After each hero's activation (each of a two-token hero's), or each Imperial group's, it takes
  that many actions as an extra activation (`s.active.extra`, logged `activated` with `extra`), its side choosing; then
  play goes on as it would have after the activation that triggered it. The Rebels' activation tokens are unchanged.
- **Tests that open doors** (Drawn In, Chain of Command; terminal tests in A New Threat and Captured): `addTest(s, rule)`
  with the mission's `interact` rule (`target` a door or token id; `by` `'rebel'`, `'imperial'`, `'hero'`, `'any'` or
  figure ids; `test={attributes, successes}` passed as `attributes`, `successes`, or `byColour`; `opens`), `removeTest(s,
  id)`. Beside a closed door (even one locked to it) or next to the token, each attribute it may test is an `interact`
  choice with `option=attribute`, costing an action; the test rolls the figure's attribute dice (an elite figure
  without dice has 1 success, a regular one none), and a failed test leaves its successes on the target for the next try.
  A pass opens the door tested, or the door `opens` names (logged `doorOpened`, cause `test`); every test is logged
  (`test`, with `rule`, `subject` and `passed`) for the mission. A door's lock stops a plain interact.
- **The runner's names:** `IATactics.incapacitate(s, id, {actions=, only=})`, `IATactics.actsAfter(s, {figure=, after=,
  actions=})` (the same as `addActsAfter`) and `IATactics.openWithTest(s, rule)` (the same as `addTest`). A door or token
  whose `s.allow` entry is `{test={attributes=, successes=}, by=}` is locked to a plain interact and opened by that test.
- **doorNoBlock:** `s.doorNoBlock[side] = true`: a closed door next to a figure of that side blocks neither that figure's
  movement nor its line of sight (Breaking Point, Captured, Generous Donations, Under Siege). The door stays closed for
  everyone else, and figures of the other side do not see back through it.
- **Terrain set during play:** `IATactics.setTerrain(s, 'x,y', kind)`, kind `'blocking'`, `'impassable'`, `'difficult'` or
  nil for clear (barricades in Breaking Point and Wanted, rubble in Incoming). The state takes its own copy of the
  squares; the built map and copied states are untouched.
- **Immune:** `f.immune = true`: the figure holds no conditions (Last Stand's Vader); any it would gain are gone once the
  choice resolves. An incapacitated figure likewise.
- **A bonus to one target's defence:** `addBonus(s, {id, target=, block=, evade=})` adds to the defence results of
  attacks on that target (spendThreat's +2 or +3 block on Vader or Weiss), beside the attack bonuses; `removeBonus` when it
  lapses.
- **Neutral figures:** a group or figure with `side='neutral'` (the captive, the saboteurs, the captured officer) stands
  on its square and blocks as figures do, but is hostile to neither side, never activates, and costs no extra to move
  through. `IATactics.setSide(s, id, side)` moves a figure's group to a side (logged `sideChanged`). `IATactics.hostile(a,
  b)` says whether two figures are hostile.
- **When an activation ends:** `opts.activationEnd(s, group)` passed to `act` runs once a group's activation is over,
  before any figure that acts after it and before the turn passes (an extra acts-after activation does not call it).
- **Doors the mission changes:** `openDoor(s, id, cause)`, `openAllDoors(s, cause)` (every closed door, each logged
  `doorOpened`) and `closeDoor(s, id, locked)` act on the real door state.

## Class cards

All 75 Core class cards are built (test-first, in `test/ia-tactics-classes.lua`): the six heroes' decks without their starting weapons, and the Military Might, Technological Superiority and Subversive Tactics decks. Their summaries, owners, XP costs and timing flags are data in `units.lua` (`IATactics.CLASS_CARDS`), with the ids of `../campaign/cards.lua`; the rules are the Class cards section of `rules.lua`.

How a mission hands them over: a hero group (or figure) takes `cards={...}`, its `classCards` from the campaign record; `IATactics.new` takes `imperialCards={...}` and `attachments={[card]=unitId}`, the deployment card each attachment sits on (the campaign record does not say yet; the Imperial player picks at setup). `T.holds(f, card)` says whether a figure benefits from a card.

When they are used, as `card` choices (`{type='card', card=, figure=, target=, target2=, option=, die=, colour=, to=}`; `{type='card'}` with no card passes):
- in an attack, three windows, each for the attacker's side and then the other side: `declare` before the dice are rolled (Trench Fighter, Vicious Strike, Weapon Expert, Gunslinger, Called Shot, For the Cause!, Experimental Arms, Show of Force, Executioner, Shock and Awe, Adaptive Weapons; Take Cover, Roll With It, Wookiee Loyalty, Decoy, Prey Upon Doubt), `modify` once they are in (Military Efficiency, Heavy Pressure, Roll With It's evades) and `after` it resolves (Staggering Blow, Snap Kick, Brutal Cleave, No Escape, Get Cocky, Suppressive Fire, Sustained Fire, Surgical Strike, Adrenaline Rush). A side with nothing to use is skipped, so the windows cost nothing when no cards are in play. A card that hands a choice to the other player (Prey Upon Doubt, Suppressive Fire, Hammer and Anvil's order) asks it as a `choose` choice;
- in an activation: Tactical Movement (at its start), Wookiee Fortitude, Rallying Shout, Force Throw, Supply Network, Expertise (after interacting), Masterstroke (after Command), and the card special actions, each costing an action once an activation: Superior Positioning, Dancing Weapon, Way of the Sarlacc, Hammer and Anvil, Riot Grenades, Technical Support, Supply Network's draw;
- in `window` pendings: after a hero rests (Battle Meditation, Exploit Weakness), at the end of an Imperial Trooper's activation (Combat Medic), and at the end of the round before Self-Destruct (Weary Target, which the Empire must use when a hero qualifies, Hidden Detonators, Shock and Awe's extra token);
- as interrupts: Sidewinder, Quick As A Whip, Disengage, Decoy's placing and attack, Exploit Weakness, Brutal Cleave, No Escape, Sustained Fire;
- as attack variants: Target Acquired, Trick Shot, and Execute with Ambush (`with=`);
- passively: the health, endurance and speed cards, Art of Movement's costs, Jetpacks, Superior Augments, Technical Support's speed, Combat Veterans, Cloaking Device, Savage Weaponry, Arc Blasters, Superior Positioning, Defensive Stance, Unstoppable, Rebel Elite, Ferocity, Cheap Shot, Rampage, Shock Troopers, No Quarter, Oppression, Endless Ranks.

A hero readies its class cards at the start of each of its activations (Rules Reference, Activation), so a hero with two activation tokens may use an exhaust card in each; the Empire's class cards are readied in the status phase (`s.exhausted`). Depleted cards stay spent for the mission (`s.depleted`); Shock and Awe's tokens are `s.cardTokens`.

## Fewer than four heroes

The Rules Reference (Campaign Setup, Reward Cards, Activation) and the Learn to Play balance a smaller party with reward cards, not by changing missions:
- **Two heroes:** each claims **Legendary**: +10 health, and a second activation token at the start of every mission. A hero group whose `cards` include `'legendary'` gets both (activations 2 unless the group says otherwise).
- **Three heroes:** each claims **Heroic**: +3 health; at the start of each mission one hero claims the second activation token (the group's `activations=2`, chosen at setup), and at the end of each round the hero holding it must give it to another hero if it can (a `heroic` card choice in the end-of-round window, the Rebels' turn after the Empire's).
- A hero with two tokens takes its second activation only after every hero has had a first (built).
- The Campaign Guide scales no mission by hero count except its rewards (credits and XP for each hero); missions scale by the threat level. The Learn to Play's tutorial alone drops the E-Web Engineer (fewer than four Rebel players) and the Probe Droid (fewer than three); the campaign's Aftermath keeps both.

Simplified, for now: cards that cost nothing and only help are used as soon as they apply (Execute's strain, Defensive Stance, Jeswandi Training, Arc Blasters' tests, Failsafe when the threat is there, Force Adept's test die, Smuggler's Luck on a failing test); "move N spaces" is N movement points; Gunslinger's other pistols and the supply deck cards (Smuggler's Luck's swap, Supply Network) are logged for the campaign, as tactics knows no items or decks; Smuggler's Luck's extra Item card is the campaign's (`extraItemDraw`).

## The dice: memory against the mod

The faces in `dice.lua` are the mod's, in its order. Our first draft from memory, as sets of faces, compared:

| Die | Agreed | Memory had | The mod has |
|---|---|---|---|
| Red | all six | | |
| Black | all six | | |
| Blue | 3 accuracy 1 damage 1 surge; 3 accuracy 2 damage; 5 accuracy 1 damage | 4 accuracy 1 damage; 2 accuracy 1 damage 1 surge; 2 accuracy 2 damage | 4 accuracy 2 damage; 2 accuracy 1 surge (no damage); 2 accuracy 1 damage |
| Green | five faces | 3 accuracy 1 damage 1 surge | 1 accuracy 1 surge (no damage) |
| Yellow | 1 surge; 1 accuracy 2 damage; 2 accuracy 1 damage | 1 damage 1 surge; 1 accuracy 1 surge; 1 accuracy 1 damage | 1 accuracy 1 damage 1 surge; 2 accuracy 1 surge; 1 accuracy 1 damage 2 surges |
| White | blank, block, evade, block and evade, dodge | a second evade | a second block and evade |

## Unit stats, checked against the cards

Read on 12 November 2026 from the deployment cards and hero sheets in the mod's cached card images, and the rest of the Core Set the same day from cards.boardwars.eu (the two elite Rebel cards, which it lacks, from the mod's cached sheet; group sizes checked against the mod's own unit table). Viewed only; numbers and our own summaries here, nothing copied. `test/ia-units.lua` holds every number below and checks `units.lua` against it. Ian Lucase is not a Core Set card.

| Unit | Group | Cost | Health | Speed | Defence | Attack | Surges | Abilities |
|---|---|---|---|---|---|---|---|---|
| Stormtrooper | 3 | 6 (2) | 3 | 4 | black | ranged blue, green | +1 damage; +2 accuracy | Squad Training (built) |
| Elite Stormtrooper | 3 | 9 (3) | 5 | 4 | black | ranged blue, green | +2 damage; +3 accuracy | Squad Training, Last Stand (built) |
| Imperial Officer | 1 | 2 | 3 | 4 | white | ranged blue, yellow | focus; +1 damage; +2 accuracy | Order (built), Cower (built) |
| Elite Imperial Officer | 1 | 5 | 5 | 4 | white | ranged blue, yellow | focus; stun; +1 damage; +3 accuracy | Executive Order, Cower (built) |
| Probe Droid | 1 | 3 | 5 | 3 | black | ranged blue, yellow, yellow | +1 damage; pierce 1; recover 1 damage | Mobile, Self-Destruct at the end of a round (built) |
| Elite Probe Droid | 1 | 5 | 7 | 4 | black | ranged blue, yellow, yellow | +2 damage; pierce 2; recover 2 damage | Mobile, Targeting Computer, Self-Destruct (built) |
| Royal Guard | 2 | 8 (4) | 8 | 5 | black | melee red, yellow, Reach | stun; pierce 1 | Sentinel, Vengeance (built) |
| E-Web Engineer | 1 | 6 | 5 | 2 | black | ranged blue, red, yellow, +3 accuracy | recover 2 damage; +1 damage | Assault, Tripod (built) |
| Elite E-Web Engineer | 1 | 8 | 7 | 3 | black, +1 block | ranged blue, red, yellow, +3 accuracy | recover 2 damage; +2 damage | Assault, Tripod (built) |
| Nexu | 1 | 4 | 6 | 6 | white | melee red, green, always Bleed | Cleave 1; pierce 2 | Mobile, Pounce, Cunning, Non-Sentient (built) |
| AT-ST (elite only) | 1 | 14 | 15 | 4 | black, black | ranged blue, red, red, +3 accuracy | blast 2; pierce 2 | Massive, Awkward, Targeting Computer (built) |
| Elite Royal Guard | 2 | 12 (6) | 10 | 5 | black, +1 evade | melee red, yellow, Reach | stun; +2 damage | Sentinel, Forward Vengeance (built) |
| Royal Guard Champion | 1 | 15 | 13 | 6 | black, white | melee red, green, yellow | bleed; pierce 2; +2 damage | Brutality, Executor (built) |
| General Weiss | 1 | 16 | 15 | 4 | black, black | ranged, any 3 dice (2 of a colour at most), +2 accuracy | 2 surges: blast 3; pierce 2 | Massive, General's Orders, Epic Arsenal (built) |
| Darth Vader | 1 | 18 | 16 | 4 | black, black | melee red, red, yellow | pierce 3; +2 damage | Brutality, Force Choke, Foresight (built) |
| Elite Nexu | 1 | 6 | 8 | 6 | white | melee red, green, always Bleed, Cleave 2 | +2 damage | Mobile, Pounce, Cunning, Non-Sentient (built) |
| IG-88 | 1 | 12 | 10 | 5 | black, +1 block | ranged, any 2 dice, +2 accuracy | recover 3 damage; +2 damage | Arsenal, Relentless, Assault (built) |
| Trandoshan Hunter | 2 | 7 (3) | 6 | 4 | black | ranged blue, green | bleed; pierce 2 | Relentless, Scattergun (built) |
| Elite Trandoshan Hunter | 2 | 10 (5) | 8 | 4 | black | ranged blue, green | focus; bleed; pierce 2 | Relentless, ACP Scattergun (built) |
| Rebel Trooper | 3 | 6 (2) | 3 | 4 | white | ranged blue, yellow | pierce 1; +1 accuracy | Aim (built) |
| Elite Rebel Trooper | 3 | 9 (3) | 5 | 4 | white | ranged blue, yellow | pierce 2; +2 accuracy | Aim, Get Into Position (built) |
| Rebel Saboteur | 2 | 5 (3) | 4 | 4 | white | ranged red, yellow, +2 accuracy | pierce 1; stun; blast 1 | Overload (built) |
| Elite Rebel Saboteur | 2 | 7 (4) | 6 | 5 | white | ranged red, yellow, +3 accuracy | pierce 2; stun; blast 1 | Overload, Priority Target (built) |
| Luke Skywalker | 1 | 10 | 10 | 5 | white, +1 block | ranged blue, green, yellow | +2 damage; recover 2 damage; +2 accuracy | Saber Strike, Inspiring (built) |
| Han Solo | 1 | 12 | 12 | 4 | white | ranged blue, green, green | +2 accuracy and +1 damage; +2 damage | Return Fire, Distracting, Cunning (built) |
| Chewbacca | 1 | 15 | 14 | 4 | black, white | ranged blue, red, yellow | +2 damage; stun; +2 accuracy | Slam, Protector (built) |
| Fenn Signis | hero | | 12, endurance 4 | 4 | black | Infantry Rifle: ranged blue, green | +1 damage; +1 accuracy | Havoc Shot, Lone Wolf (healthy side only) (built) |
| Gaarkhan | hero | | 14, endurance 4 | 4 | black | Vibro-Ax: melee red, yellow | pierce 1; Cleave 1 | Charge, Rage (built) |
| Diala Passil | hero | | 12, endurance 5 | 4 | white | Plasteel Staff: melee green, yellow, Reach | stun; +1 damage | Precise Strike, Foresight (built) |
| Gideon Argus | hero | | 10, endurance 5 | 4 | black | Holdout Blaster: ranged blue, yellow | pierce 2 | Command, Disabling Shot (healthy side) (built) |
| Jyn Odan | hero | | 10, endurance 4 | 5 | white | Vintage Blaster: ranged green, green | +1 damage; +1 accuracy | Quick Draw, Opportunist (healthy side) (built) |
| Mak Eshka'rey | hero | | 10, endurance 5 | 4 | white | Longblaster: ranged blue, blue | +1 damage; pierce 1 | Ambush, Covert (healthy side) (built) |

Costs are the deployment cost with the reinforcement cost in brackets; a group of one has no reinforcement cost printed. Wounded sides: Fenn and Gaarkhan endurance 3, speed 3; Diala, Gideon and Mak endurance 4, speed 3; Jyn endurance 3, speed 4. The heroes' starting weapons and attribute dice (both sides, in `units.lua` and `test/ia-units.lua`) were read on cards.boardwars.eu on 12 November 2026. General Weiss's base is kept at 2 by 2 like the AT-ST's. Checked against the mod's unit table on 17 November 2026 (`docs/notes/imperial-assault-mod-features.md`): Luke Skywalker attacks with blue, green and yellow dice, as his card shows at full size (an earlier read of a small image had blue, blue, yellow); the regular Rebel Saboteur has no endurance, as no deployment card prints one, so the mod's 4 strain for it is a slip in its own table.

What the first draft had wrong: the probe droid's speed, dice, surges and Self-Destruct (an end-of-round effect, not an action); the royal guard's health, speed, Reach, surges and abilities; the E-Web's cost, speed, passive accuracy, surges and Assault; the nexu's cost, dice, Mobile and surges; the AT-ST's second defence die, dice, passive accuracy and surges; the officer's focus surge; the elite stormtrooper's accuracy; Squad Training (the attacker must be next to another friendly Trooper, not the target); Gaarkhan's and Diala's health; reinforcement costs on groups of one.

Still open:
- **Base sizes** are not printed on the cards. The mod's own script gives the nexu 2 by 2, the AT-ST 2 by 3 and the E-Web 1 by 2, which look like token sizes, not bases; `units.lua` keeps the nexu at 2 by 1 and the AT-ST at 2 by 2.
- **Recovering damage on a miss** is settled: Recover works even on a miss (Miss, Recover).
- **Printed block** (`block=1`, the elite E-Web) is read as adding to its defence results when it defends.

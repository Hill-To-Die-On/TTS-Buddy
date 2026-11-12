# Imperial Assault tactics

The tactical rules for Imperial Assault: movement, line of sight, counting spaces, attacks, conditions, activations and rounds, placing, deploying and reinforcing, and the list of legal choices. Pure Lua with no Tabletop Simulator calls, Lua 5.2 compatible, like the Flamme Rouge and Horrified rules. The rules decide what is legal and what happens; a player (Buddy or a person) only chooses from `IATactics.legal(state)`.

**Trust: partly checked.** Written from memory of the Rules Reference Guide, in our own words, against the rules coverage list (`../rules-coverage.md`). The dice faces come from the mod's own dice table. The unit numbers were checked against the cards on 12 November 2026 (below). Readings the Learn to Play settles are marked in the list of readings; the Rules Reference Guide is still not cached on this PC.

Missions are not here. When to deploy, objectives, briefings and win conditions belong to the mission script, which calls `deploy`, `reinforce` and `place`, hooks the end of each round, and reads what happened from `state.log`.

## Files

Load in this order (also in `files.json`): the map loader `../maps/map.lua`, then `dice.lua`, `units.lua`, `map.lua`, `sight.lua`, `rules.lua`. They add to one global table, `IATactics`.

| File | What it holds |
|---|---|
| `dice.lua` | The six dice as data (the mod's faces), rolling from a supplied random function, adding up a roll |
| `units.lua` | Deployment cards and heroes as data |
| `map.lua` | The adapter from Buddy's map format, edges and doors, legal steps, movement, the rule switches |
| `sight.lua` | Line of sight, adjacency, counting spaces |
| `rules.lua` | The state, activations, attacks, conditions, damage, rounds, placing, deploying, reinforcing, legal choices, the state check |

Tests, all Lua suites run with Fengari:

| Suite | Marker | Covers |
|---|---|---|
| `test/ia-tactics.lua` | `Imperial Assault tactics tests passed` | the map adapter, movement, units, activations, rounds, interacting, legal choices |
| `test/ia-tactics-sight.lua` | `Imperial Assault line of sight tests passed` | line of sight and counting, single lines and whole figures |
| `test/ia-tactics-attack.lua` | `Imperial Assault attack tests passed` | dice, attacks, surges, conditions, damage, wounding |
| `test/ia-tactics-coverage.lua` | `Imperial Assault rules coverage tests passed` | one test for each rule id in `../rules-coverage.md`, on its own position, mostly on the training yard |
| `test/ia-units.lua` | `Imperial Assault unit card tests passed` | every unit number against its card; recovering damage, printed accuracy and block, Bleed on every attack, Assault, Awkward |
| `test/ia-tactics-skirmish.lua` | `10 seeded Imperial Assault skirmishes passed` | ten seeded skirmishes to the end with random legal choices (about 25 seconds) |

## The grid format

Maps are written in **Buddy's map format, `../maps/FORMAT.md`**, and read through its loader `IAMap`. `IATactics.buildMap` is a thin adapter: it takes a definition as given to `IAMap.define` (only `rows` is required) and builds the rules' own map. `IATactics.new{map=IAMap.maps['training-yard'], ...}` works as it is.

Two additions this engine asked for are now in FORMAT.md and checked by `IAMap.validate`:
- `impassable = {'9,6 S', '10,6 S'}`: impassable edges, such as a railing or a ledge. They stop movement but not sight, and the squares stay adjacent (Learn to Play).
- A door's `at` may be a list, `{'5,2 S', '6,2 S'}`, for a door wider than one square.

How the rules read a map:
- Squares are `(x, y)` from `(1, 1)` at the north-west. Corners are `(x, y)` from `(0, 0)`; square `(x, y)` spans corners `(x-1, y-1)` to `(x, y)`. Sight lines run between corners.
- A wall, a closed door or the map edge stops movement, adjacency, counting and sight. An impassable edge stops movement only.
- Terminals, crates, mission tokens and objectives can be interacted with from their own square or next to it. A point with `blocks=true` makes its square one no figure may enter, though sight passes over it (UNSURE). Entrances and deployment points are kept for deploying.
- Figures stand on an anchor square (their north-west square) with a footprint `w` by `h`. Position keys are `'x,y'` for small figures and `'x,y:wxh'` otherwise.

## Using it

```lua
local s = IATactics.new{map=IAMap.maps['training-yard'], mode='campaign', threat=0, threatLevel=3, groups={
  {id='fenn', side='rebel', unit='fenn', figures={{id='fenn', at={1,4}}}},
}}
IATactics.deploy(s, {id='troopers', unit='stormtrooper', point='green', ready=true})
local choices = IATactics.legal(s)                         -- each has a type, its parameters and a key
IATactics.act(s, choices[1], {random=myRandom, endOfRound=missionEndOfRound})
assert(IATactics.check(s) == nil)                          -- nil means the state is legal
```

Choice types: `activate`, `move`, `spend`, `strain`, `attack`, `interact`, `rest`, `recover`, `special`, `surges`, `ordered`, `end` (described at the top of `rules.lua`). Also: `reach`, `sight`, `distance`, `adjacent`, `targets`, `place`, `deploy`, `reinforce`, `heroesDown`, `addGroup`, `point`, `copy`, `lastSide`. `random(n)` returns 1 to n. `endOfRound(s, round)` runs during the status phase, after threat rises and cards are readied (the Learn to Play's order), for the deploy and reinforce step and the end-of-round effects. `s.allow` lists the tokens Imperial figures may interact with in a campaign (`true`) and the doors a mission locks to them (`false`).

## Rules covered by passing tests

Every rule id in `../rules-coverage.md` has a test in `test/ia-tactics-coverage.lua`, except R6 (Assault is tested in `test/ia-units.lua`), A9 (rerolls), A11 (attribute tests) and S1 to S4 (the mission layer). Beyond the list, the other suites cover:
- **Movement**: hostile figures costing 1 more to enter and never charging for being next to them; walls, closed doors, impassable edges; Mobile and Massive; large figures sliding, turning, blocked by narrow gaps and figures.
- **Line of sight**: walls crossed, grazed at their end, or run along; lines starting or ending on a wall; lines along edges and through corners of figures; two lines that overlap never counting together; opposite target corners; round the inside corner of an L-shaped room; diagonal neighbours across a wall end; large targets partly in view; the quick wall test checked against the general one in 9,280 cases.
- **Attacks**: every affordable set of surge abilities, costs over 1, pierce from the weapon and from surges, blast on every other adjacent figure, conditions only with damage, focus gained from a surge, heroes recovering strain with a surge.
- **Legal choices**: every offered choice accepted and leaving a legal state, keys all different, illegal choices refused without changing anything; ten seeded skirmishes on two maps, random and aggressive, light and heavy, checked after every choice, with a seed replaying exactly.

## Our readings, and what the Learn to Play settled

Where the coverage list marks a rule "check", or says nothing, this is what the rules do now. On 12 November 2026 the Learn to Play guide (cached from the mod) settled some of them: **settled** means it agrees with what the engine did; **changed** means the engine and its test were changed to match it; **open** still waits for the Rules Reference Guide, which is not cached yet.

1. **Hostile figures and movement. Settled.** Entering a hostile figure's square costs 1 more; friendly figures cost nothing extra; no figure ends its move on another. Being next to one costs nothing.
2. **Diagonals (M6). Open.** The guide allows diagonal moves but says nothing of corners. Refused when any wall touches the shared corner, even one that only ends there; and, by default, refused past a square the step could not enter (blocking, impassable, no square). `IATactics.RULES.diagonalPastTerrain = true` switches to the other reading. Figures never stop a diagonal step.
3. **Impassable terrain (M5, L5). Settled, one part open.** An impassable border stops movement, the squares on either side stay adjacent, and sight passes. Whether counting spaces passes over it (G1) is open.
4. **Counting spaces (G1). Open.** Goes as a figure would move: round walls, closed doors and blocking terrain, and not diagonally past them; through figures and other terrain.
5. **Sight lines touching figures (L4). Partly changed.** The guide's two lines may not overlap, so two lines from one corner along the same grid line never count together: a figure straight between two others now blocks, and so do three in a column (the first draft let the lines along their edges through). Whether a line that only touches a figure's or blocking square is clear is still open.
6. **Sight lines touching walls. Open.** Blocked anywhere between their ends, including grazing the end of a wall. A line may start or end on a wall; it is judged as leaving or entering the figure's square from just inside the corner.
7. **The two target corners (L1). Changed.** Any two different corners of one target square, opposite corners included, as long as the two lines do not overlap. The first draft wanted two corners on one edge; `IATactics.RULES.sightCornersShareEdge = true` brings it back.
8. **Symmetry (L7). Open, better.** Under the new L1, 2 of 91 sampled pairs on the yard see one way only (5,3 and 3,6; 5,7 and 8,3), down from 4. Both turn on lines grazing a wall end (reading 6).
9. **Adjacent figures always have sight** of each other unless a wall separates them (L6). **Open.**
10. **Reach (G3)** needs sight as well as 2 spaces. **Open.**
11. **Stunned (C3)** stops attacks and movement points; other actions are allowed. **Open.**
12. **Bleeding (C4)** strikes after each action, except the action that discards it. **Open.**
13. **Weakened (C5)** is 1 fewer surge attacking and 1 fewer block defending. **Open**, and the least certain.
14. **Hidden (C2)** takes 2 off the accuracy of attacks against it; a hidden attacker gains 1 surge and is then revealed. **Open.**
15. **What needs damage (A8). Settled.** Conditions from surges, and Blast, need the target to suffer at least 1 damage. Focus, recovering strain and recovering damage need only a hit (that half open).
16. **Blast (A10). Settled.** Every figure (and object) next to the targeted square, friend or foe, the attacker included. Objects are not modelled.
17. **Heroes recovering strain** with 1 surge is always open to heroes, once an attack. **Open.** The guide confirms Recover removes damage or strain; Imperial cards' recover surges now heal damage (`heal`).
18. **Repeating actions (R5). Changed.** Any two actions, the same one twice included, but only heroes may attack twice; other figures attack once unless they have Assault.
19. **Wounded heroes (H2, H3). Settled.** A wounded hero discards strain past its wounded endurance and keeps the normal activation rules (two actions). A withdrawn hero leaves the map and never activates again. Whether conditions stay on wounding is open.
20. **Two-hero campaigns. Changed.** Each hero may have two activation tokens (a reward card gives them); a hero's second activation waits until every hero has had a first. Sides still alternate.
21. **Large figures (M12, L8). Changed.** They no longer move diagonally. They slide a square at a time keeping their shape, paying the extra costs once if any square entered is difficult or holds a hostile figure; a 2 by 1 base turns a quarter about one of its squares for 1 point, keeping half its squares (settled). Sight from and to any single square (settled).
22. **Massive** is treated like Mobile for movement: no extra costs, may pass through figures and blocking terrain, may not stop there. Pushing is not modelled. **Open.**
23. **Interacting (I1 to I4). Changed.** Any figure may open a door, Imperial figures included, unless the mission locks it (`s.allow[door] = false`, as Aftermath does); crates by heroes only (settled); tokens as the mission says, so Imperial figures only with `s.allow[token] = true`. In a skirmish anyone may (open). Crates are taken (removed); terminals and tokens are reported to the mission.
24. **Terminals that block** (`blocks=true`): no figure may enter, sight passes over. **Open.**
25. **Deploying (D1 to D5). Partly settled.** Figures go on the free squares nearest the point, the point's own square included (settled); ties north then west are ours. Deploying and reinforcing happen in the status phase after threat rises (changed; see R7), and those groups are ready next round. A group whose last figure is defeated cannot be reinforced: its card goes back to the hand (changed). When a group deployed by a mission event in the activation phase may first activate is open.
26. **The Imperial Officer's order. Settled** against the card: in a campaign another friendly figure within 2 spaces may interrupt to perform a move, so it gains movement points equal to its speed. The skirmish version (2 movement points) is not built.

Not covered yet: pushing, Cleave, rerolls (so Squad Training and Targeting Computer), attribute tests (A11), hero abilities, class and command cards, hazardous terrain, and every card ability marked `implemented=false` in `units.lua`.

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

Read on 12 November 2026 from the deployment cards and hero sheets in the mod's cached card images (viewed only; numbers and our own summaries here, nothing copied). `test/ia-units.lua` holds every number below and checks `units.lua` against it.

| Unit | Group | Cost | Health | Speed | Defence | Attack | Surges | Abilities |
|---|---|---|---|---|---|---|---|---|
| Stormtrooper | 3 | 6 (2) | 3 | 4 | black | ranged blue, green | +1 damage; +2 accuracy | Squad Training (not built) |
| Elite Stormtrooper | 3 | 9 (3) | 5 | 4 | black | ranged blue, green | +2 damage; +3 accuracy | Squad Training, Last Stand (not built) |
| Imperial Officer | 1 | 2 | 3 | 4 | white | ranged blue, yellow | focus; +1 damage; +2 accuracy | Order (built), Cower (not built) |
| Elite Imperial Officer | 1 | 5 | 5 | 4 | white | ranged blue, yellow | focus; stun; +1 damage; +3 accuracy | Executive Order (the move half built), Cower |
| Probe Droid | 1 | 3 | 5 | 3 | black | ranged blue, yellow, yellow | +1 damage; pierce 1; recover 1 damage | Mobile, Self-Destruct at the end of a round (not built) |
| Elite Probe Droid | 1 | 5 | 7 | 4 | black | ranged blue, yellow, yellow | +2 damage; pierce 2; recover 2 damage | Mobile, Targeting Computer, Self-Destruct (not built) |
| Royal Guard | 2 | 8 (4) | 8 | 5 | black | melee red, yellow, Reach | stun; pierce 1 | Sentinel, Vengeance (not built) |
| E-Web Engineer | 1 | 6 | 5 | 2 | black | ranged blue, red, yellow, +3 accuracy | recover 2 damage; +1 damage | Assault (built), Tripod (not built) |
| Elite E-Web Engineer | 1 | 8 | 7 | 3 | black, +1 block | ranged blue, red, yellow, +3 accuracy | recover 2 damage; +2 damage | Assault (built), Tripod (not built) |
| Nexu | 1 | 4 | 6 | 6 | white | melee red, green, always Bleed | Cleave 1 (not built); pierce 2 | Mobile, Pounce, Cunning, Non-Sentient (not built) |
| AT-ST (elite only) | 1 | 14 | 15 | 4 | black, black | ranged blue, red, red, +3 accuracy | blast 2; pierce 2 | Massive, Awkward (built), Targeting Computer (not built) |
| Fenn Signis | hero | | 12, endurance 4 | 4 | black | weapon to confirm | | Havoc Shot, Lone Wolf (healthy side only) |
| Gaarkhan | hero | | 14, endurance 4 | 4 | black | weapon to confirm | | Charge, Rage |
| Diala Passil | hero | | 12, endurance 5 | 4 | white | weapon to confirm | | Precise Strike, Foresight |

Costs are the deployment cost with the reinforcement cost in brackets; a group of one has no reinforcement cost printed. Wounded sides: Fenn and Gaarkhan endurance 3, speed 3; Diala endurance 4, speed 3.

What the first draft had wrong: the probe droid's speed, dice, surges and Self-Destruct (an end-of-round effect, not an action); the royal guard's health, speed, Reach, surges and abilities; the E-Web's cost, speed, passive accuracy, surges and Assault; the nexu's cost, dice, Mobile and surges; the AT-ST's second defence die, dice, passive accuracy and surges; the officer's focus surge; the elite stormtrooper's accuracy; Squad Training (the attacker must be next to another friendly Trooper, not the target); Gaarkhan's and Diala's health; reinforcement costs on groups of one.

Still open:
- **Hero attacks.** The starting weapons are in the hero class decks, whose card sheets are not cached; they cache when the class decks are taken out on the table once.
- **Base sizes** are not printed on the cards. The mod's own script gives the nexu 2 by 2, the AT-ST 2 by 3 and the E-Web 1 by 2, which look like token sizes, not bases; `units.lua` keeps the nexu at 2 by 1 and the AT-ST at 2 by 2.
- **Recovering damage on a miss.** A recover surge works only on a hit here, like focus and recovering strain (reading 15).
- **Printed block** (`block=1`, the elite E-Web) is read as adding to its defence results when it defends.

# Imperial Assault tactics

The tactical rules for Imperial Assault: the map grid, movement, line of sight, attacks, conditions, activations and rounds, and the list of legal choices. Pure Lua with no Tabletop Simulator calls, Lua 5.2 compatible, like the Flamme Rouge and Horrified rules. The rules decide what is legal and what happens; a player (Buddy or a person) only chooses from `IATactics.legal(state)`.

**Trust: drafted.** Written from memory of the Rules Reference Guide, in our own words, and tested only against positions we drew ourselves. Nothing has been checked against the cards, the dice or the books yet. Every unit stat and every die face is marked to confirm.

Missions are not here. Deployment, reinforcement, objectives, briefings and win conditions belong to the mission script, which reads what happened from `state.log`.

## Files

Load in this order (also in `files.json`): `dice.lua`, `units.lua`, `map.lua`, `sight.lua`, `rules.lua`. They all add to one global table, `IATactics`.

| File | What it holds |
|---|---|
| `dice.lua` | The six dice as data, rolling from a supplied random function, adding up a roll |
| `units.lua` | Deployment cards and heroes as data |
| `map.lua` | The grid format, edges and doors, legal steps, movement |
| `sight.lua` | Line of sight, adjacency, counting spaces |
| `rules.lua` | The state, activations, attacks, conditions, damage, rounds, legal choices, the state check |

Tests: `test/ia-tactics.lua` (grid, movement, units, activations, rounds, legal choices), `test/ia-tactics-sight.lua` (line of sight and counting), `test/ia-tactics-attack.lua` (dice, attacks, conditions, damage), `test/ia-tactics-skirmish.lua` (ten seeded skirmishes played to the end with random legal choices).

## The grid format

A map is a plain table; only `rows` is required.

```lua
{
  name = 'Fixture',
  rows = {               -- one string per row, top row first; one character per square
    '..d.#',
    '.bx..',
  },
  walls = { {2,0, 2,1}, {0,2, 3,2, 'impassable'} },   -- runs along grid lines, corner coordinates
  edges = { {x=3, y=2, side='e', kind='impassable'} }, -- or single square sides
  doors = { {id='door-1', line={4,0, 4,2}, open=false, opens='any'} },
  tokens = { {id='terminal-1', kind='terminal', at={1,2}, by='any'} },
}
```

- **Squares** are `(x, y)`, from `(1, 1)` at the top left. Characters: `.` clear, `d` difficult, `b` blocking, `x` impassable space, `#` or a space for no square. Short rows are padded with no squares.
- **Corners** are `(x, y)` from `(0, 0)` at the top left; square `(x, y)` spans corners `(x-1, y-1)` to `(x, y)`. A wall between squares `(2, 1)` and `(3, 1)` is `{2,0, 2,1}`; a wall under squares `(1, 3)` to `(4, 3)` is `{0,3, 4,3}`.
- **Edges**: `wall` (the default) stops movement, adjacency, counting and sight; `impassable` stops movement only. Every edge facing no square is a wall, so the map's outline needs no walls drawn.
- **Doors** cover a straight run of edges. A closed door is a wall; an open one is nothing. `opens` says who may open it: `any`, `rebel`, `imperial` or `none` (for doors a mission opens itself).
- **Tokens** are anything a figure can interact with. Interacting is reported in the log as `{event='interact', token=, kind=, figure=}` for the mission script to act on.
- **Figures** stand on an anchor square, their top-left square, with a footprint `w` by `h` (1 by 1 small; 2 by 1, 1 by 2 or 2 by 2 large). Position keys are `'x,y'` for small figures and `'x,y:wxh'` otherwise.

Converting from another format: list each row of squares as a string, then give every wall, door and railing as a run in corner coordinates.

## Using it

```lua
local s = IATactics.new{map=def, mode='campaign', threat=0, threatLevel=3, groups={
  {id='troopers', side='imperial', unit='stormtrooper', figures={{id='st1', at={10,1}}, {id='st2', at={11,1}}}},
  {id='fenn', side='rebel', unit='fenn', figures={{id='fenn', at={1,8}}}},
}}
local choices = IATactics.legal(s)                        -- each has a type, its parameters and a key
IATactics.act(s, choices[1], {random=myRandom})           -- random(n) returns 1 to n
assert(IATactics.check(s) == nil)                         -- nil means the state is legal
```

Choice types: `activate`, `move`, `spend`, `strain`, `attack`, `interact`, `rest`, `recover`, `special`, `surges`, `ordered`, `end`. They are described at the top of `rules.lua`. Also useful: `reach`, `sight`, `distance`, `adjacent`, `targets`, `addGroup` (for deploying and reinforcing), `copy`, `lastSide`.

## Rules covered by passing tests

- **Grid**: terrain characters, wall runs and single edges, doors, tokens, the map edge and missing squares as walls, uneven rows, refusing bad maps.
- **Movement**: one point a square, diagonals included; +1 to enter difficult terrain, nothing to leave it; +1 to enter a hostile figure's square, passing through it but never stopping on a figure; friendly figures free to pass; walls, closed doors and impassable edges stop movement; blocking and impassable spaces cannot be entered; no diagonal step past the end of a wall; Mobile and Massive; large figures sliding, turning, blocked by narrow gaps and by figures; difficult terrain under any square of a large figure.
- **Line of sight**: corner-to-corner with two lines to two corners of one target square sharing an edge; walls crossed, grazed at their end, or run along; lines starting or ending on a wall; figures and blocking terrain blocking only their inside; lines along edges and through corners of figures; difficult and impassable terrain and impassable edges not blocking; doors; round the inside corner of an L-shaped room; diagonal neighbours across a wall end; large targets partly in view; adjacent figures; the quick wall test checked against the general one in 9,280 cases.
- **Counting spaces**: diagonals as one, round wall ends, through figures, to the nearest square of a large figure, closed and open doors.
- **Dice**: six faces each, the right kinds of result on each, rolling in order from the supplied function, totals, refusing unknown dice and faces.
- **Attacks**: ranged attacks hitting or missing on accuracy against counted spaces (including counting round a corner); melee needing adjacency and never checking accuracy; Reach; surge abilities listed as every affordable set, each once; costs over 1; evade cancelling surges; dodge; block; pierce from the weapon and from surges; blast hitting every other adjacent figure.
- **Conditions**: stunned (no attack, no movement, an action to discard), bleeding (strain or damage after each action, strain becoming damage past endurance, free to discard), weakened, focused (the extra green die, then spent; gained from a surge), hidden (2 more accuracy needed; discarded after attacking); stun, bleed and weaken landing only with damage.
- **Damage**: Imperial figures defeated and removed; heroes wounded (damage cleared, wounded stats) then withdrawn; rest; strain for movement points, twice, never past endurance; heroes recovering strain with a surge.
- **Activations and rounds**: two actions; move twice; movement points kept through the activation and lost at its end; one attack; rest once; special actions once; automatic end when nothing is left; deployment groups activating figure by figure, then exhausted; sides alternating, and one side carrying on when the other has none ready; the end of the round readying groups, raising threat, passing initiative in skirmish and keeping the Rebels first in a campaign; a hero with two activations; doors and tokens; the Imperial Officer's order.
- **Legal choices**: every offered choice accepted and leaving a legal state; keys all different; illegal choices refused without changing anything; ten seeded skirmishes, random and aggressive, light and heavy, played to the end with the state checked after every choice, and a seed replaying exactly.

## UNSURE: rules we were not sure of, and what we chose

1. **Hostile figures and movement.** The brief asked for extra cost for leaving or entering squares *next to* hostile figures. As we remember Imperial Assault, there is no such cost: entering a square *with* a hostile figure costs 1 more, a figure may pass through hostile and friendly figures, and no figure ends on another. We built that and tested that adjacency costs nothing.
2. **Diagonals past a wall end.** A diagonal step (and diagonal adjacency) is refused when any wall touches the shared corner, even a wall that only ends there. A diagonal past the corner of blocking terrain or of a figure is allowed.
3. **Impassable edges** stop movement only, not adjacency, counting or sight.
4. **Sight lines touching figures.** A line running along an edge of a figure's or blocking square, or through its corner, is clear, even between two such squares. So three figures in a column do not block sight past them. This follows the rule as we remember it, but the consequence is surprising and should be checked first.
5. **Sight lines touching walls** are blocked anywhere between their ends, including grazing the end of a wall. A line may start or end on a wall; it is then judged as leaving or entering the figure's square from just inside the corner.
6. **The two target corners** must share an edge of one target square ("two adjacent corners"), rather than being any two corners.
7. **Adjacent figures always have sight** of each other, unless a wall separates them.
8. **Counting spaces** goes round walls and closed doors but through figures and every kind of terrain, blocking terrain included.
9. **Reach** needs sight as well as 2 spaces.
10. **Stunned** stops attacks and movement points (move actions, spending, strain for movement); other actions are allowed.
11. **Bleeding** strikes after each action, except the action that discards it.
12. **Weakened** is 1 fewer surge attacking and 1 fewer block defending. This is the least certain condition.
13. **Hidden** asks 2 more accuracy of ranged attacks and does nothing to melee.
14. **What needs damage:** stun, bleed, weaken and blast need at least 1 damage dealt; focus and recovering strain need only a hit.
15. **Blast** hits every other figure next to the target, friend or foe, the attacker included.
16. **Heroes recovering strain** with 1 surge is always open to heroes, once an attack.
17. **Wounded heroes** keep their conditions and their strain (up to the wounded endurance), and keep two actions.
18. **Two-hero campaigns**: a group can have two activations a round; the rules alternate sides between them. Whether the real rule gives each hero two activations is to confirm.
19. **Large figures** (simplified): they slide a square at a time keeping their shape, each square making a legal step, paying the extra costs once if any square entered is difficult or holds a hostile figure; a 2 by 1 base can turn a quarter about one of its squares for 1 point.
20. **Massive** is treated like Mobile for movement: no extra costs, may pass through figures and blocking terrain, may not stop there. Pushing is not modelled.
21. **Doors**: any figure may open one from a square beside it unless the map says otherwise. Whether Imperial figures may open doors in the campaign is to confirm, and is per door through `opens`.
22. **The Imperial Officer's order** is our reading of the card: another friendly figure within 2 spaces moves at once with movement points equal to its speed.
23. **Dice faces** are all from memory.

Not covered yet: pushing, Cleave, rerolls (so Squad Training), recovering damage from abilities, attribute tests, class cards, hero abilities, command cards, hazardous terrain, line of sight for figures off the map, and every card ability marked `implemented=false` in `units.lua`.

## Unit stats to confirm

All from memory, every one to confirm against the card. The survey of the Workshop mod should check them.

| Unit | Group | Cost | Health | Speed | Defence | Attack | Surges | Abilities |
|---|---|---|---|---|---|---|---|---|
| Stormtrooper | 3 | 6 (2) | 3 | 4 | black | ranged blue, green | +1 damage; +2 accuracy | Squad Training (not built) |
| Elite Stormtrooper | 3 | 9 (3) | 5 | 4 | black | ranged blue, green | +2 damage; +2 accuracy | Squad Training (not built) |
| Imperial Officer | 1 | 2 (2) | 3 | 4 | white | ranged blue, yellow | +1 damage; +2 accuracy | Order (built) |
| Probe Droid | 1 | 3 (3) | 5 | 4 | black | ranged green, yellow | +1 damage; +2 accuracy | Self-Destruct (not built) |
| Royal Guard | 2 | 8 (4) | 5 | 4 | black | melee red, yellow | +1 damage; bleed | Guardian (not built) |
| E-Web Engineer | 1 | 5 (5) | 5 | 3 | black | ranged blue, red, yellow | pierce 2; +1 damage | none listed |
| Nexu (2 by 1) | 1 | 6 (6) | 6 | 6 | white | melee red, yellow | bleed; +1 damage | none listed |
| AT-ST (2 by 2, Massive) | 1 | 14 (14) | 15 | 4 | black | ranged red, red, green | blast 2; +2 damage | Massive (built) |
| Fenn Signis | hero | | 12, endurance 4 | 4 | black | ranged blue, green | +1 damage; +2 accuracy | none listed |
| Gaarkhan | hero | | 13, endurance 4 | 4 | black | melee red, yellow | +1 damage; stun | none listed |
| Diala Passil | hero | | 10, endurance 5 | 4 | white | melee green, yellow, Reach | +1 damage; stun | none listed |

Costs are deployment cost with the reinforcement cost in brackets. The wounded side is drafted as 1 less endurance and speed 3 for each hero.

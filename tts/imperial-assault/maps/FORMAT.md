# Imperial Assault map grids: Buddy's format

**Trust: drafted.** Written 11 November 2026. This is Buddy's own way of writing down a mission map as a grid of squares, so the tactics engine (`tts/imperial-assault/tactics/`) can work out movement, line of sight and range exactly. A map file is data only. Nothing in it is copied from the game's books or the mod's images; it describes where the squares, walls and markers are.

## A map file

Each map is a Lua file in `tts/imperial-assault/maps/` that registers one table with `IAMap.define`:

```lua
IAMap.define{
  id = 'training-yard',            -- lower case, unique
  name = 'Training yard',          -- for people
  mission = nil,                   -- the mission it belongs to, if any
  trust = 'drafted',               -- drafted, tested, played, reviewed
  how = 'made up for the tests',   -- how it was worked out
  sure = 'high',                   -- high, medium or low
  rows = {                         -- the squares, north row first
    '##......##',
    '#........#',
    '....bb....',
    '....bb..dd',
    '..........',
  },
  walls = {'3,2 E', '3,3 E'},      -- extra walls on square edges
  doors = {{id='door-1', at='6,5 S'}},
  points = {
    {kind='entrance', at='1,3'},
    {kind='deployment', id='green', colour='green', at='9,1'},
    {kind='terminal', id='terminal-red', colour='red', at='7,2'},
  },
}
```

## Squares

- `x` is the column, counted from 1 at the west (left) edge; `y` is the row, counted from 1 at the north (top) edge. North is the top of the map as the mod lays it out.
- A square is written `'x,y'`, for example `'4,2'`.
- Every row string has the same length. Each character is one square:

| Character | Meaning | Movement | Line of sight |
| --- | --- | --- | --- |
| `.` | Open floor | Costs 1 to enter | Clear |
| `d` | Difficult terrain | Costs 1 more to enter | Clear |
| `b` | Blocking terrain | Can't enter | Blocked |
| `x` | Impassable terrain (a square; for a border between two squares, see impassable edges below) | Can't enter | Clear |
| `#` | Not a square (outside the map, or solid) | Can't enter | Blocked |

Anything not listed is an error, so a mistake is caught by the map test rather than played.

## Edges

- **Map edges.** The edge between a square and `#`, or the outside of the grid, is always a wall. You don't write those down.
- **Walls** (`walls`) are written `'x,y S'`, where the side is `N`, `E`, `S` or `W` of that square. `'3,2 E'` and `'4,2 W'` are the same wall, and listing both is an error. A wall blocks movement and line of sight along that edge.
- **Impassable edges** (`impassable`) are written like walls, `{'9,6 S', '10,6 S'}`: the Learn to Play's dotted red border between two spaces, such as a railing or a ledge. Figures can't move across one, but the two squares stay adjacent and line of sight passes. An edge is a wall, an impassable edge, a blocking edge or a door, never two of them.
- **Blocking edges** (`blocked`) are written like walls too: the Rules Reference's blocking terrain on only one edge of a space, drawn as a solid red line along that edge (a shelf, a console). Figures can't move or count spaces through one, and it blocks line of sight; Massive figures may cross it, which is why it is not a wall.
- **Doors** (`doors`) sit on an edge in the same way: `{id, at='x,y S', colour}`. A door wider than one square lists its edges, `at={'5,2 S', '6,2 S'}`, and opens and closes as one. A closed door works like a wall. Opening one is game state, kept by the tactics engine, not in the map file.

Whether a figure may move or see diagonally past the corner of a wall is a rule, not map data, so the tactics engine decides it (see `../rules-coverage.md`).

## Points

`points` lists things that sit on squares. Each has a `kind`, an `at` square, and optional `id`, `colour`, `size` and `blocks` fields:

| Kind | Meaning |
| --- | --- |
| `entrance` | Where the heroes enter. |
| `deployment` | A deployment point; `colour` is green, yellow, red or blue, as printed on the map. |
| `terminal` | A terminal; `colour` names it. |
| `crate` | A supply crate. |
| `token` | A mission token; `colour` is neutral, red, blue, green or yellow, and `id` names it in the mission script. |
| `objective` | Any other marked square a mission script names. |

A point may sit on a square no figure can enter only when it really does, with `onTerrain=true` (a cannon on blocking ground, the four points on a walker's pad); never the entrance.

`blocks=true` means the point's object also blocks movement into its square. By the Rules Reference, terminals, crates and tokens never block movement or sight, so the mark is only for an object a mission says blocks.

## Interior spaces

Optional `interior` lists the squares that are interior spaces (Massive figures cannot enter them in a campaign), each a square `'x,y'` or an area's name. `IAMap.isInterior(map, x, y)` tells.

## Printed walls that block nothing

When a mission says a printed wall blocks nothing, leave it out of `walls` and say why in the map's header and in a mission rule.

## Areas

Optional `areas` names groups of squares a mission refers to, such as `{['storage-room']={'5,2', '6,2'}, atrium={...}}`. Every square must be on the map, and no square may be in two areas. `IAMap.areaOf(map, x, y)` gives a square's area.

## Where a map comes from

- `how` and `sure` say how the map was worked out and how sure it is, as in every Buddy profile; `source` says where it was read.
- A map with no entrance (the heroes deploy anywhere, as in Under Siege) names a square in `reachFrom` for the reachability check.
- An optional `tiles` list records which map tiles make it up: the guide's tile labels (`'22B'`), or `{name, at, rotation}` for the mod's own tiles, for checking against the table.
- Optional `table` gives where the map sits on the mod's table and how big one square is in world units, as `{x, z, rotation, square}`. That's for placing figures; the tactics engine doesn't need it. While it is missing, `alignment` says how the mod's own model of the map fits the grid offline (the layout from `docs/notes/imperial-assault-mod-features.md`, D3) and what a live reading is still to confirm.

## Checking a map

`IAMap.validate(def)` lists every problem: rows of different lengths, unknown characters, walls, impassable edges, blocking edges or doors that aren't on a real edge or are listed twice, points that are off the map or on a square that can't be entered, area squares off the map or in two areas, and squares that can't be reached. `test/ia-maps.lua` runs it on every map in this folder. A square counts as reachable if a figure can walk to it from the entrance by orthogonal steps, with every door open and ignoring figures; impassable and blocking edges stop that walk. A map that fails isn't loaded.

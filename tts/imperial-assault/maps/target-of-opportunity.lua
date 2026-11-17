-- Target of Opportunity, a green side mission of the Core Set campaign: its playable grid in Buddy's map format
-- (maps/FORMAT.md). Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide
-- page 15), by laying a square grid over the scan as the Aftermath reader did: one square is about 108.5 pixels there
-- (the grid's north-west corner at pixel 308,267 of the page), and the board fills 14 columns by 13 rows. Every token
-- sat squarely in one square of that grid. Walls are the dark rims along tile edges; where two tiles meet with floor
-- running across the jigsaw seam there is no wall. Terrain is the red outlines round single squares or pairs
-- (blocking); there is no blue (difficult) outline on this map. Only coordinates and our own labels are here. The
-- working crops are in the library, TTS Buddy/mission-reads/crops/target-of-opportunity-*.png.
--
-- Cross-checked on 12 November 2026: the file drawn over the scan, and the darkness across every internal edge measured
-- (a straight seam reads like the board edge, a jigsaw seam or open floor lighter). It agreed square by square.
--
-- North is the top of the guide's map. The mod's own model of it fits this grid offline: see alignment.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end

IAMap.define{
  id = 'target-of-opportunity', name = 'Target of Opportunity', mission = 'target-of-opportunity',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square at 1.2 to 3 times zoom; walls read by eye from the tile rims and jigsaw seams',
  source = 'Core Campaign Guide, page 15, read 12 November 2026',
  rows = {
    '#######..#####',   -- 1: an end piece (36A) at 8,1 to 9,1, a Stormtrooper at 8,1
    '######....####',   -- 2: the entry room (22A, columns 7 to 10, rows 2 to 5); a crate at 10,2
    '######..b.####',   -- 3: the Rebel entrance at 8,3; a bank of lockers at 9,3 to 9,4 (blocking)
    '######..b.####',   -- 4
    '######....#..#',   -- 5: Stormtroopers at 7,5 and 10,5; an end piece (36A) at 12,5 to 13,5, green point and Officer
    '#######..#....',   -- 6: the crossing's north arm (26A) at 8,6 to 9,6; the briefing room (21A, columns 11 to 14, rows 6 to 10)
    '........b.....',   -- 7: the west corridor (32A, then 30A, columns 1 to 6), the crossing (26A, columns 7 to 10); a desk at 9,7 (blocking)
    '..............',   -- 8: the terminal at 13,8 in the briefing room
    '...####..#....',   -- 9: the room outside the Cell (28A, columns 1 to 3, rows 9 to 11); the crossing's south arm at 8,9 to 9,9
    '.....#........',   -- 10: the Cell (33A) at 4,10 to 5,11; the Archive (23A, columns 7 to 10, rows 10 to 13)
    '.....#.b...#..',   -- 11: a cabinet at 8,11 (blocking); the data core at 9,11; end pieces (36A) at 11,11 to 11,12 and 13,11 to 14,11
    '######.....###',   -- 12
    '######....####',   -- 13: the red point at 8,13
  },
  walls = {
    '3,8 S',    -- the corridor's south rim over the room outside the Cell (that room opens north only at 1,8 to 2,9)
    '10,10 E',  -- the Archive against the briefing room
    '11,10 S',  -- the briefing room against the end piece behind the Archive, which opens only west into the Archive
  },
  doors = {
    {id='cell-door', at={'3,10 E', '3,11 E'}},    -- the Cell's west side, two squares wide
    {id='archive-door', at={'8,9 S', '9,9 S'}},   -- the Archive's north side, two squares wide
  },
  points = {
    {kind='entrance', at='8,3'},
    {kind='deployment', id='green-1', colour='green', at='3,7'},
    {kind='deployment', id='green-2', colour='green', at='12,5'},
    {kind='deployment', id='red', colour='red', at='8,13'},
    {kind='terminal', id='terminal', at='13,8'},
    {kind='crate', at='10,2'},
    {kind='crate', at='1,7'},
    {kind='crate', at='14,6'},
    {kind='crate', at='12,10'},
    {kind='token', id='data-core', colour='neutral', at='9,11'},
  },
  areas = {
    cell = block(4, 10, 5, 11),      -- tile 33A, named by the guide
    archive = block(7, 10, 10, 13),  -- tile 23A, named by the guide
  },
  tiles = {'21A', '22A', '23A', '26A', '28A', '30A', '32A', '33A', '36A', '36A', '36A', '36A'}, -- as the guide lists them
  -- Where the labels put them: 32A the corridor's west end (label at 1,8), 30A the corridor (6,8), 26A the crossing
  -- (10,8), 28A the room outside the Cell (3,11), 33A the Cell (5,10), 23A the Archive (7,13), 21A the briefing room
  -- (11,10); 22A, the entry room, is the only tile left. The four 36A end pieces: 8,1 to 9,1, 12,5 to 13,5 (label at
  -- 12,5), 11,11 to 11,12 (label at 11,11) and 13,11 to 14,11 (label at 14,11).
  -- Least sure: the walls where tiles meet without a tab (3,8 S, 10,10 E, 11,10 S), read from the dark rims; the small
  -- consoles drawn about the briefing room, read as pictures with no terrain outline.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -4.52, z -1.15, square 4.500, turn 0, 5 of 5 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, terminal and crates sit.",
}

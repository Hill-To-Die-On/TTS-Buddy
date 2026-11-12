-- Impounded, a story mission of the Core campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 22). The
-- squares are smaller on this page: one square is 84 pixels, with square edges at page x = 198 + 84k and
-- y = 411 + 84k, found from the rooms' floor lines and checked against the small figures, whose bases sit centred
-- in their squares to within 5 pixels. The board fills 17 columns by 14 rows: row 1 holds only the entrance tile,
-- and column 17 only the east side of the Nexu pen. Each square was then read by eye on the gridded scan. Walls were
-- checked by measuring how dark each grid edge is (walls and the map border about 54 to 68 on a 0 to 255 scale, open
-- seams 85 and lighter) and by eye on closer crops; red and blue outlines by picking out strongly red or blue pixels
-- along each edge. Only coordinates and our own labels are here.
--
-- North is the top of the guide's map. Not lined up with the mod's 3D table yet: see alignment below.
IAMap.define{
  id = 'impounded', name = 'Impounded', mission = 'impounded',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 84 pixels a square and read square by square; walls also measured by edge darkness',
  source = 'Core Campaign Guide, page 22, read 12 November 2026',
  rows = {
    '##############..#',   -- 1: the entrance tile (15 and 16)
    '............#...#',   -- 2: the west office (1 to 4), the second office (5 to 8), the central tile (9 to 12), the north-east room (14 to 16)
    '..b..bb.........#',   -- 3: desks block 3,3 and 6,3 to 7,3 (solid red outlines); a short link at 13
    '................#',   -- 4
    '........#..##....',   -- 5: the central tile narrows to 10 and 11; the Nexu pen starts (14 to 17)
    '#..##............',   -- 6: the west office's alcove (2 and 3); sand (6 to 8); the passage (9 to 12); sand (13)
    '#####..........b.',   -- 7: a grate blocks 16,7 (solid red outline)
    '###..............',   -- 8: the west yard (4 to 7) and the ship's landing pad (8 to 13) start
    '###......bb.....#',   -- 9: the ship blocks 10,9 to 11,10; the south-east yard (14 to 16)
    '###......bb...d.#',   -- 10: machinery makes 15,10 difficult (blue outline)
    '###.............#',   -- 11
    '###..bb......####',   -- 12: stacked cargo blocks 6,12 and 7,12
    '###.....b....####',   -- 13: a gun emplacement blocks 9,13
    '#########..######',   -- 14: the hatch tile below the landing pad (10 and 11)
  },
  walls = {
    '4,2 E', '4,3 E', '4,5 E',   -- between the two offices; only row 4 is open (a jigsaw seam). 4,3 E is a little
                                 -- lighter than the others and may be open
    '8,2 E',                     -- the second office against the central tile, north of the office door
    '6,5 S', '7,5 S', '8,5 S',   -- the second office against the sand below it
    '14,4 S', '15,4 S', '16,4 S',  -- the north-east room against the Nexu pen
    '8,7 S', '9,7 S', '10,7 S', '11,7 S', '12,7 S', '13,7 S',  -- the sand and the passage against the landing pad
    '7,8 E', '7,9 E', '7,12 E', '7,13 E',  -- the west yard against the landing pad (rows 10 and 11 are open)
    '13,8 E', '13,9 E',          -- the landing pad against the pen and the south-east yard (rows 10 and 11 are open)
    '14,8 S',                    -- the pen against the south-east yard, west of the pen door
  },
  -- Dotted red borders. The west yard has a trench edge round 5,9 and down the west side of 5,10 to 5,12, and another
  -- along the north of 7,10; a ledge with plants runs round the west and north of 13,10 to 13,11; a table runs north
  -- to south across the edge 10,3 E in the central tile; a short dotted line crosses the pen at 14,5 S. The last two
  -- are short and faint on the scan.
  impassable = {
    '5,9 E', '5,9 S', '4,10 E', '4,11 E', '4,12 E', '7,9 S',
    '13,9 S', '12,10 E', '12,11 E',
    '10,3 E',
    '14,5 S',
  },
  doors = {
    {id='office-door', at={'8,3 E', '8,4 E'}},   -- two squares wide, from the second office to the central tile
    {id='yard-door', at={'10,5 S', '11,5 S'}},   -- two squares wide, from the central tile down to the passage
    {id='pen-door', at={'15,8 S', '16,8 S'}},    -- two squares wide, from the Nexu pen to the south-east yard
  },
  -- The passage (9 to 12, rows 6 and 7) meets the sand at 8 and at 13 along straight seams with no jigsaw. Those four
  -- edges (8,6 E, 8,7 E, 12,6 E, 12,7 E) measure darker than an open seam but clearly lighter than a wall, and the sand
  -- on both sides has a grated threshold strip, so they are read as open. If they are walls instead, the yard door
  -- leads nowhere and the pen opens only by the pen door.
  points = {
    {kind='entrance', at='16,1'},
    {kind='deployment', id='green-west', colour='green', at='4,13'},
    {kind='deployment', id='green-east', colour='green', at='16,11'},
    {kind='deployment', id='blue', colour='blue', at='10,14'},   -- where the hatch goes later
    {kind='terminal', id='clamp-controls', at='1,5'},
    {kind='token', id='pilot', colour='green', at='17,8'},       -- in the pen's south-east corner
    {kind='crate', at='7,2'},
    {kind='crate', at='10,8'},
  },
  tiles = {'01B', '02B', '05B', '10B', '14B', '18B', '22A', '23A', '25A', '28A', '31A', '35A', '36A', '36A', '38A', '38A'}, -- as the guide lists them
  table = nil,
  alignment = 'Not lined up with the mod\'s 3D table yet. Line it up from a live load: read where the loaded map\'s doors, terminal and crates sit on the table.',
}

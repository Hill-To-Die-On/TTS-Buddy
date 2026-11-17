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
-- Cross-checked square by square on 12 November 2026 by a second reader, on new gridded crops of the same scan
-- (mission-reads/crops/impounded-x-*.png): the grid lines up with the tile edges to within about 8 pixels, and every
-- red edge on the board was found by scanning each grid edge for strongly red pixels. One wall was wrong (4,3 E, now
-- open) and the passage ends were settled as open; see the notes below. Everything else was confirmed.
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment below.
IAMap.define{
  id = 'impounded', name = 'Impounded', mission = 'impounded',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 84 pixels a square and read square by square; walls also measured by edge darkness; cross-checked square by square on 12 November 2026 from the printed wall art and a red-pixel scan of every edge',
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
    '4,2 E', '4,5 E',            -- between the two offices. Rows 3 and 4 are a two-square jigsaw opening (cross-checked
                                 -- 12 Nov: the seam line stops at the top of row 3, a tab sits in each row, and the second
                                 -- office has wall panels only in rows 2 and 5), so 4,3 E is open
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
  -- are short and faint on the scan; the cross-check traced their dashes pixel by pixel: the table line covers row 3
  -- only, and the pen line column 14 only.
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
  -- The passage ends: settled as open (cross-checked 12 Nov). Columns 8 and 9, and 12 and 13, in rows 6 and 7 are each
  -- one two-by-two tile, half sand and half corridor (the same tile turned round), not two one-square strips: the sand
  -- halves carry no tile label of their own, and the guide's 16 tiles match the 16 pieces on the board only if each
  -- pair is one tile. The grated strip on the sand half is the doorway, with no wall border, so 8,6 E, 8,7 E, 12,6 E and
  -- 12,7 E are open. They are also the only way between the north rooms and the south yards.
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
  -- CHECK (12 Nov cross-check): not map data, for the mission's setup.positions. The two Nexu portraits are circles two
  -- squares across, centred (to within about a sixth of a square) on the corner of 16,5, 17,5, 16,6 and 17,6 (the
  -- Elite) and of 14,7, 15,7, 14,8 and 15,8 (the regular). The tactics engine lays a Nexu's 2 by 1 base east from its
  -- top-left anchor, so the mission's anchors 17,5 and 15,7 put the bases on 17,5 to 18,5 (off the map) and 15,7 to
  -- 16,7 (onto the grate). Anchors 16,5 and 14,7, the top-left square of each portrait as in the other missions, keep
  -- both bases inside their portraits; which row each base takes is not printed.
  tiles = {'01B', '02B', '05B', '10B', '14B', '18B', '22A', '23A', '25A', '28A', '31A', '35A', '36A', '36A', '38A', '38A'}, -- as the guide lists them
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -5.73, z 21.06, square 4.400, turn 180?, 2 of 2 markers matched with no mirror. Only two markers were matched, so a half turn fits as well as the true one and the origin lands well off the table centre: treat it as unknown until checked live. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, terminal and crates sit.",
}

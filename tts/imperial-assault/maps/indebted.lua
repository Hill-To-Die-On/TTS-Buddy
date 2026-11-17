-- Indebted, a red side mission of the Core Set campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 9), by laying
-- a square grid over the scan (2611 by 3556 pixels): one square is about 84 pixels there, the grid's top-left corner
-- at pixel 83,260, and the board fills 16 columns by 15 rows. Read square by square from zoomed crops; red outlines
-- also picked out by colour (crops in the library's mission-reads\crops\indebted-*.png). Walls are the thick dark
-- borders where two tiles meet without a join; thin grey lines and the jigsaw joins are seams. Only coordinates and our
-- own labels here.
--
-- Cross-checked on 12 November 2026: the file drawn over the scan, and the darkness across every internal edge measured
-- (a straight seam reads like the board edge, a jigsaw seam or open floor lighter). It found one straight seam the
-- first reading had left open (8,6 and 9,6 S); everything else agreed.
--
-- North is the top of the guide's map. The mod's own Indebted model fits this grid offline, to be confirmed
-- live: see alignment below.
IAMap.define{
  id = 'indebted', name = 'Indebted', mission = 'indebted',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square from zoomed crops; red outlines also picked out by colour',
  source = 'Core Campaign Guide, page 9, read 12 November 2026',
  rows = {
    '######......####',   -- 1: the north forest, 7,1 to 12,6
    '#....#.bb.b.####',   -- 2: the north-west room 2,2 to 5,5; wreckage (blocking) at 8,2, 9,2 and 11,2; yellow point at 12,2
    '..bb.....b......',   -- 3: crates at 1,3 and 1,4; consoles (blocking) at 3,3 and 4,3; the yellow cannon at 5,3;
                          --    corridors at 6,3 to 6,4 and 13,3 to 13,4; wreckage at 10,3; the north-east room 14,3 to 16,5
    '................',   -- 4: the Nexu at 8,4
    '#....#......#...',   -- 5: a terminal at 3,5; green point at 5,5
    '######......##..',   -- 6: the Cell, 15,6 to 16,7, behind its door
    '#######...####..',   -- 7: Shortatha at 15,7
    '#######..b.....#',   -- 8: the central forest 8,7 to 11,10; the tree (blocking) at 10,8; a crate at 11,8; the east forest 12,8 to 15,11
    '#######.....bd..',   -- 9: a rock (blocking) at 13,9 inside the pool (difficult); the entrance strip 16,9 to 16,10
    '#######.....dd..',   -- 10: the entrance at 16,10
    '########..#....#',   -- 11: a corridor at 9,11 to 10,11
    '#######....#####',   -- 12: the south room 8,12 to 11,15; green point at 8,12
    '#######.b...####',   -- 13: a crate at 8,13; the green cannon's emplacement (blocking) at 9,13; an alcove at 12,13 to 12,14
    '#######.....####',   -- 14
    '#######....#####',   -- 15: a terminal at 10,15
  },
  -- The green pulse cannon stands on blocking terrain: a thin solid red outline runs round all four sides of 9,13,
  -- just inside the square (checked on a 3x zoom of the scan on 12 November 2026, crops in the library's
  -- grid-work\indebted-*.png). So 9,13 is blocking, and the cannon's point sits on it with onTerrain=true; heroes
  -- interact with the cannon from a square next to it.
  walls = {
    '11,8 E',   -- the crate's corner of the central forest against the east forest (both borders drawn, paper between)
    '15,7 S',   -- the Cell against the east forest
    '8,6 S', '9,6 S',   -- the north forest against the central forest, west of the jigsaw tab at 10,6 (straight seam)
  },
  doors = {{id='cell-door', at={'15,5 S', '16,5 S'}}}, -- two squares wide, between the north-east room and the Cell
  points = {
    {kind='entrance', at='16,10'},
    {kind='deployment', id='yellow', colour='yellow', at='12,2'},
    {kind='deployment', id='green-1', colour='green', at='5,5'},
    {kind='deployment', id='green-2', colour='green', at='8,12'},
    {kind='terminal', id='terminal-1', at='3,5'},    -- the north-west room
    {kind='terminal', id='terminal-2', at='16,3'},   -- the north-east room
    {kind='terminal', id='terminal-3', at='10,15'},  -- the south room
    {kind='crate', at='1,3'},
    {kind='crate', at='1,4'},
    {kind='crate', at='11,8'},
    {kind='crate', at='8,13'},
    {kind='token', id='cannon-yellow', colour='yellow', at='5,3'},   -- the Imperial mission tokens: pulse cannons
    {kind='token', id='cannon-red', colour='red', at='14,3'},
    {kind='token', id='cannon-green', colour='green', at='9,13', onTerrain=true},
    {kind='token', id='shortatha', colour='red', at='15,7'},        -- the Rebel mission token
  },
  areas = {
    cell = {'15,6', '16,6', '15,7', '16,7'},   -- tile 33A, the Cell
  },
  tiles = {'01A', '04A', '06A', '18A', '22A', '23A', '28A', '33A', '36A', '36A', '39A', '39A', '39A'}, -- as the guide lists them
  -- Only 33A (the Cell) is named on the page; the small labels on the other tiles are not read.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -5.42, z 1.36, square 4.050, turn 0, 7 of 7 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's cell door, terminals and pulse cannons sit.",
}

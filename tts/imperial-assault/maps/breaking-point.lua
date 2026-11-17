-- Breaking Point, a story mission of the Core campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 21). The
-- page scan was gridded by fitting the grid to the map's own square lines and outlines (the autocorrelation guess was
-- out of phase here): one square is 117.8 pixels, with square edges at page x = 142 + 117.8k and y = 292 + 117.8k,
-- and the board fills 12 columns by 10 rows. Each square was then read by eye on the gridded scan. Walls were checked
-- by measuring how dark each grid edge is (walls and the map border about 59 to 68 on a 0 to 255 scale, open seams
-- 85 and lighter) and by eye on closer crops of every seam. Only coordinates and our own labels are here.
--
-- Cross-checked square by square on 12 November 2026 by a second reader on fresh crops of the same scan (same grid,
-- confirmed against the tile edges): every square, the two rubble outlines, every seam, the four doors, the caches,
-- barricades, crates and deployment points agree, and nothing was changed. No difficult or impassable outlines are
-- printed (checked on a colour-boosted crop). The pipe between columns 2 and 3 of the west room, the viewport at 9,6 and
-- the light strip across the big south room (rows 8 and 9) are floor art: the square lines run through them and they
-- have no red or blue outline. No E-Web is drawn on this map.
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment below.
--
-- The mission has no entrance: the Rebels set up on any empty squares. The format needs one entrance to check that
-- every square can be reached, so the entrance point below (7,7, in the middle of the big south room) is only an
-- anchor for that check, not a place where heroes enter. A mission script must not use it.
IAMap.define{
  id = 'breaking-point', name = 'Breaking Point', mission = 'breaking-point',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 117.8 pixels a square and read square by square; walls also measured by edge darkness; cross-checked square by square on 12 November 2026',
  source = 'Core Campaign Guide, page 21, read 12 November 2026',
  rows = {
    '....########',   -- 1: the west room (1 and 2) and the west corridor (3 and 4) are one open tile, rows 1 to 6
    'b.......####',   -- 2: rubble blocks 1,2 (solid red outline); the top-centre room starts (5 to 8)
    '.b.........#',   -- 3: rubble blocks 2,3; the north-east room starts (9 to 11)
    '............',   -- 4: the east room's column 12 starts
    '....#..#....',   -- 5: the top-centre room narrows to 6 and 7
    '............',   -- 6: the big south room's top row (5 to 9), where the barricades stand
    '##..........',   -- 7: the south-west room (3 and 4), the big south room (5 to 9), the south-east room (10 to 12)
    '##..........',   -- 8
    '##..........',   -- 9
    '##..########',   -- 10: the south-west room's foot
  },
  walls = {
    '4,2 E',                    -- the west corridor against the top-centre room, north of the west door
    '4,6 E',                    -- the west corridor against the big south room
    '4,9 E',                    -- the south-west room against the big south room (rows 7 and 8 are open, a jigsaw seam)
    '9,5 S',                    -- the north-east room against the big south room
    '9,6 E', '9,7 E',           -- the big south room against the north-east and south-east rooms (rows 8 and 9 are open)
    '10,6 S',                   -- the north-east room against the south-east room, west of the south-east door
  },
  doors = {
    {id='west-door', at={'4,3 E', '4,4 E'}},         -- two squares wide, from the west corridor to the top-centre room
    {id='east-door', at={'8,3 E', '8,4 E'}},         -- two squares wide, from the top-centre room to the north-east room
    {id='south-west-door', at={'3,6 S', '4,6 S'}},   -- two squares wide, at the top of the south-west room
    {id='south-east-door', at={'11,6 S', '12,6 S'}}, -- two squares wide, at the top of the south-east room
  },
  points = {
    {kind='entrance', at='7,7'},  -- NOT a real entrance: only anchors the reachability check (see the note above)
    {kind='deployment', id='green-south-west', colour='green', at='3,10'},
    {kind='deployment', id='green-south-east', colour='green', at='11,9'},
    {kind='token', id='cache-yellow-1', colour='yellow', at='1,1'},
    {kind='token', id='cache-yellow-2', colour='yellow', at='6,2'},
    {kind='token', id='cache-green-1', colour='green', at='4,1'},
    {kind='token', id='cache-green-2', colour='green', at='10,3'},
    {kind='token', id='cache-red-1', colour='red', at='1,3'},
    {kind='token', id='cache-red-2', colour='red', at='8,2'},
    {kind='token', id='cache-blue-1', colour='blue', at='8,4'},
    {kind='token', id='cache-blue-2', colour='blue', at='12,5'},
    -- The barricades stand across the big south room's top row. The mission makes them impassable terrain, so they
    -- are not marked blocks=true here.
    {kind='token', id='barricade-1', colour='neutral', at='5,6'},
    {kind='token', id='barricade-2', colour='neutral', at='6,6'},
    {kind='token', id='barricade-3', colour='neutral', at='7,6'},
    {kind='token', id='barricade-4', colour='neutral', at='8,6'},
    {kind='crate', at='2,2'},
    {kind='crate', at='10,7'},
  },
  tiles = {'18B', '20B', '21B', '24B', '25B', '28B', '31B', '39B'}, -- as the guide lists them
  -- Where the guide's labels put some of them: 25B the top-centre room (label at 5,2), 24B the north-east room (label
  -- at 9,3), 28B the south-east room (label at 12,9), 18B the south-west room's foot (label at 4,10), 31B the south-west
  -- room's rows 7 and 8 (label at 3,8), 39B its row 9 (label at 4,9).
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -7.55, z 11.65, square 5.034, turn 180?, 2 of 2 markers matched with no mirror. Only two markers were matched, so a half turn fits as well as the true one and the origin lands well off the table centre: treat it as unknown until checked live. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, caches and crates sit.",
}

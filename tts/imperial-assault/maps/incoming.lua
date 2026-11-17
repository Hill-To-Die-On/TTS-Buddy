-- Incoming, a Core Set campaign story mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 32), by
-- laying a square grid over the scan: square 1,1's top-left corner sits at about 1137,873 on the page; one square is
-- about 129 pixels across and 131 down (the scan is slightly stretched); the board fills 11 columns by 18 rows. Walls
-- are where the tiles' dark borders meet flat (no puzzle tab); openings are the two squares either side of a tab. Edge
-- darkness measured walls at about 56 to 65 on a 0 to 255 scale, but the jungle and the dark floors measure 60 to 80
-- too, so every join was also checked by eye on zoomed crops. Only coordinates and our own labels are here.
--
-- The building is entered only through the jungle path at 5,11 to 6,11 into the Corridor: the building's outer
-- walls face the jungle everywhere else. Unsure: the pond's blue border is read as difficult terrain on 10,16 to 11,16,
-- 9,17 to 11,17 and 8,18 to 10,18 (the green point at 8,18 sits inside the border); 3,2 E and 3,3 E (the north-west
-- room into the hall) are read as open, flanked by pillars.
IAMap.define{
  id = 'incoming', name = 'Incoming', mission = 'incoming',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; tile joins checked by eye and by edge darkness',
  source = 'Core Campaign Guide, page 32, read 12 November 2026',
  rows = {
    '###....####',   -- 1: the hall (4 to 7)
    '..........#',   -- 2: the north-west room (1 to 3), the hall, the workshop (8 to 10)
    '...........',   -- 3: the workshop reaches column 11
    '...#..#....',   -- 4: the hall narrows to 5 to 6
    '..##..##...',   -- 5: a closet at 1,5 to 2,5; the Corridor starts at 5,5
    '#..........',   -- 6: the Corridor's arms (4 to 7) between two side rooms; a closet at 10,6 to 11,6
    '#........##',   -- 7
    '..........#',   -- 8: the west room (1 to 4), the Corridor (5 to 6), the east room (7 to 10)
    '...........',   -- 9: a closet at 11,9 to 11,10
    '........b..',   -- 10: a blocking machine in the east room at 9,10; the jungle path (5 to 6) starts
    '..........#',   -- 11
    '#......####',   -- 12: a closet at 2,12 to 3,12; the jungle (4 to 7)
    '..........#',   -- 13
    '..........#',   -- 14
    '...........',   -- 15
    '.........dd',   -- 16: the pond (difficult)
    '........ddd',   -- 17
    '#######ddd.',   -- 18
  },
  walls = {
    '2,5 S',                                  -- the north-west closet against the west side room
    '9,5 S', '9,6 E',                         -- the workshop and its closet against the east side room
    '4,7 S', '7,7 S',                         -- the Corridor's arms against the west and east rooms
    '4,8 E', '4,9 E', '4,10 E', '4,11 E',     -- the west room against the Corridor and the jungle path
    '6,8 E', '6,9 E', '6,10 E', '6,11 E',     -- the Corridor and the jungle path against the east room
    '4,11 S', '7,11 S',                       -- the west and east rooms against the jungle
    '3,12 E', '2,12 S', '3,12 S',             -- the south-west closet against the jungle
    '3,14 S', '8,14 S',                       -- jungle tiles meeting flat
    '3,15 E', '7,15 E', '4,15 S', '5,15 S', '6,15 S', '7,15 S',  -- round the south of the stone path's tile (03A)
  },
  blocked = {'2,9 E', '2,10 E', '3,9 S'},     -- the west room's office partition (solid red lines)
  points = {
    {kind='entrance', at='6,17'},
    {kind='deployment', id='green-1', colour='green', at='3,17'},
    {kind='deployment', id='green-2', colour='green', at='8,18'},
    {kind='deployment', id='red', colour='red', at='6,6'},   -- where the blast door goes
    {kind='terminal', id='terminal-1', at='2,3'},
    {kind='terminal', id='terminal-2', at='10,4'},
    {kind='terminal', id='terminal-3', at='3,10'},
    {kind='terminal', id='terminal-4', at='8,10'},
    {kind='crate', at='10,2'},
    {kind='crate', at='1,5'},
    {kind='crate', at='11,9'},
    {kind='crate', at='2,12'},
  },
  areas = {
    corridor = {'5,5', '6,5', '4,6', '5,6', '6,6', '7,6', '4,7', '5,7', '6,7', '7,7', '5,8', '6,8', '5,9', '6,9'}, -- tile 26B
  },
  tiles = {'03A', '05A', '10A', '12A', '14A', '14A', '22B', '23B', '24B', '25B', '26B', '28B', '32B', '32B', '36B', '36B', '36B', '36B', '38B'}, -- as the guide lists them
  -- Where the guide's labels put some of them: 25B the hall, 28B the north-west room, 24B the workshop, 26B the
  -- Corridor, 32B the two side rooms, 36B the four closets, 23B the east room, 38B the jungle path, 03A the stone
  -- path, 12A and 10A the southern jungle, 05A the pond.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 0.80, z 0.00, square 3.600, turn 0, 8 of 8 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's terminals and crates sit.",
}

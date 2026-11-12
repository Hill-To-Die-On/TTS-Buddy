-- Luxury Cruise, a mission of the Core campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 19). The
-- page scan was gridded by finding the period and phase of its edge strength: one square is 104 pixels there, with
-- square edges at page x = 287 + 104k and y = 271 + 104k, and the board fills 11 columns by 15 rows. Each square was
-- then read by eye on the gridded scan, and every seam between rooms on a closer crop. Seams were also measured
-- across the edge: a seam where the puzzle tab of one tile joins the next is flat (about 100 on a 0 to 255 scale),
-- while a straight seam with wall art on both sides dips to about 60 to 70; the straight ones are walls here. Only
-- coordinates and our own labels are here.
--
-- North is the top of the guide's map. Not lined up with the mod's 3D table yet: see alignment below.
IAMap.define{
  id = 'luxury-cruise', name = 'Luxury Cruise', mission = 'luxury-cruise',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 104 pixels a square and read square by square; seams also measured by darkness across the edge',
  source = 'Core Campaign Guide, page 19, read 12 November 2026',
  rows = {
    '###....####',   -- 1: the top room (4 to 7)
    '.......####',   -- 2: the north-west room (1 to 3) opens into the top room through a puzzle seam on rows 2 and 3
    '.....b.####',   -- 3: a console blocks 6,3 (solid red outline)
    '...........',   -- 4: the east room starts (8 to 11)
    '...........',   -- 5: the west corridor (1 and 2), the brown room (3 to 7), the east room
    '..........b',   -- 6: a pod blocks 11,6 (solid red outline)
    '...........',   -- 7
    '..........b',   -- 8: a pod blocks 11,8 (solid red outline)
    '..#........',   -- 9: the south-centre room starts (4 to 7); the east room's south row
    '.........##',   -- 10: the west rooms (1 to 3), the south-centre room, the closet (8 and 9)
    '.........##',   -- 11
    '...#..#####',   -- 12: the crate nook (1 to 3) and the south corridor (5 and 6)
    '......#####',   -- 13: the pool room (1 to 4) and the south corridor
    '......#####',   -- 14: the south room (5 and 6) opens into the pool room on rows 14 and 15
    '#.....#####',   -- 15
  },
  walls = {
    '3,4 E',                                -- straight part of the seam between the north-west and top rooms (less sure: tokens cover it)
    '3,4 S', '4,4 S', '7,4 S',              -- the brown room's north side, either side of the north door
    '2,5 E', '2,6 E',                       -- the west corridor against the brown room (rows 7 and 8 are an open puzzle seam)
    '7,4 E',                                -- the top room against the east room
    '7,5 E', '7,8 E',                       -- the brown room against the east room, either side of the east door
    '4,8 S', '5,8 S', '6,8 S', '7,8 S',     -- the brown room's south side against the south-centre room
    '7,9 E',                                -- the south-centre room against the east room
    '3,11 S',                               -- the west room against the crate nook at 3,12
    '4,13 E',                               -- the pool room against the south corridor
  },
  doors = {
    {id='west-door', at={'1,4 S', '2,4 S'}},     -- two squares wide, from the north-west room down to the west corridor
    {id='north-door', at={'5,4 S', '6,4 S'}},    -- two squares wide, from the top room down to the brown room
    {id='east-door', at={'7,6 E', '7,7 E'}},     -- two squares wide, from the brown room to the east room
    {id='closet-door', at={'7,10 E', '7,11 E'}}, -- two squares wide, from the south-centre room to the closet
  },
  points = {
    {kind='entrance', at='6,9'},
    {kind='deployment', id='green', colour='green', at='1,7'},
    {kind='terminal', id='terminal-north', at='5,1'},
    {kind='terminal', id='terminal-north-west', at='1,3'},
    {kind='terminal', id='terminal-centre', at='6,6'},
    {kind='terminal', id='terminal-east', at='9,7'},
    {kind='terminal', id='terminal-south-west', at='2,14'},
    {kind='crate', at='7,4'},
    {kind='crate', at='1,8'},
    {kind='crate', at='8,9'},
    {kind='crate', at='3,12'},
  },
  tiles = {'20A', '21A', '23A', '24A', '25A', '28A', '29A', '31A', '32A', '32A', '35A', '35A', '35A'}, -- as the guide lists them
  -- Where the guide's labels put some of them: 21A the brown room; 35A the west corridor, the corridor at 3,10 to
  -- 4,11 and the south corridor; 32A the closet and the south room; 31A the west room at 1,10 to 2,11. The rest are
  -- not matched to rooms here.
  table = nil,
  alignment = 'Not lined up with the mod\'s 3D table yet. Line it up from a live load: read where the loaded map\'s doors, terminals and crates sit on the table.',
}

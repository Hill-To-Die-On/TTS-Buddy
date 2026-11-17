-- Means of Production, a mission of the Core campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 20). The
-- map is drawn smaller than on the other pages: the faint square lines inside the Hangar give one square as 82.6
-- pixels, with square edges at page x = 1140.5 + 82.6k and y = 184.4 + 82.6k, and the board fills 14 columns by 16
-- rows. Each square was then read by eye on the gridded scan, and every seam on a closer crop. Seams were also
-- measured across the edge: a seam where the puzzle tab of one tile joins the next is flat (about 100 on a 0 to 255
-- scale), while a straight seam with wall art on both sides dips to about 60; the straight ones are walls here. The
-- faint blue outlines (difficult terrain) were read on a colour-boosted crop. Only coordinates and our own labels are
-- here.
--
-- Cross-checked square by square on 12 November 2026 by a second reader on fresh crops of the same scan (same grid,
-- confirmed against the tile edges): every square, the marsh and pond outlines, the couch, machine and pit outlines,
-- every seam, the three doors, the points and the Hangar area agree, and nothing was changed. The two straight forest
-- walls round 5,4 carry the black border art that the map's outer edges have; the seam at 1,6 E (under the entrance
-- marker) has none, so it is open. No E-Web is drawn on this map (the E-Web Engineer is reserved).
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment below.
IAMap.define{
  id = 'means-of-production', name = 'Means of Production', mission = 'means-of-production',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 82.6 pixels a square and read square by square; seams also measured by darkness across the edge; cross-checked square by square on 12 November 2026',
  source = 'Core Campaign Guide, page 20, read 12 November 2026',
  rows = {
    '###########..#',   -- 1: the data core room (12 and 13)
    '##.....d###..#',   -- 2: the north forest (3 to 8); a marsh (difficult) at 8,2
    '##.....dd#....',   -- 3: the marsh reaches 8,3 and 9,3; the north-east room (11 to 14)
    '##.......#..b.',   -- 4: a couch blocks 13,4 and 13,5 (solid red outline)
    '#....#...#..b.',   -- 5: the south-west forest (2 to 5) and the forest arm (7 to 9)
    '...dd##..#....',   -- 6: the entrance cap (1); a pond (difficult) from 4,6; the forest arm narrows to 8 and 9
    '..ddd........#',   -- 7: the Hangar (6 to 11) and the red corridor (12 and 13)
    '#ddd....xx...#',   -- 8: the Hangar's pit (impassable, dotted red outline) at 9,8 to 10,9
    '#####...xx...#',   -- 9
    '#####........#',   -- 10
    '#####........#',   -- 11
    '#####........#',   -- 12
    '######.......#',   -- 13: the south-west room (7 to 10) and the south-east room (11 to 13)
    '######.b.....#',   -- 14: a machine blocks 8,14 (solid red outline)
    '######.......#',   -- 15
    '######....####',   -- 16
  },
  walls = {
    '5,4 E', '5,4 S',                       -- straight seams in the forest round 5,4 (the tiles join by puzzle tabs at 3,4 to 4,4 and 5,2 to 5,3)
    '5,7 E', '5,8 E',                       -- the forest against the Hangar's west side
    '11,6 S',                               -- the north-east room against the Hangar's north-east corner
    '11,7 E', '11,8 E', '11,11 E', '11,12 E', -- the Hangar against the red corridor, either side of the east door
    '7,12 S', '10,12 S', '11,12 S',         -- the Hangar's south side (8,12 and 9,12 are an open puzzle seam into the south-west room)
    '10,13 E',                              -- the south-west room against the south-east room (rows 14 and 15 are an open puzzle seam)
  },
  doors = {
    {id='hangar-north-door', at={'8,6 S', '9,6 S'}}, -- two squares wide, from the forest into the Hangar
    {id='core-door', at={'12,2 S', '13,2 S'}},       -- two squares wide, from the north-east room up to the data core room
    {id='hangar-east-door', at={'11,9 E', '11,10 E'}}, -- two squares wide, from the Hangar to the red corridor
  },
  points = {
    {kind='entrance', at='1,6'},
    {kind='deployment', id='green', colour='green', at='8,2'},
    {kind='deployment', id='yellow', colour='yellow', at='6,12'},
    {kind='deployment', id='red-west', colour='red', at='8,16'},
    {kind='deployment', id='red-east', colour='red', at='13,15'},
    {kind='token', id='data-core', colour='red', at='13,1'},
    {kind='crate', at='6,9'},
    {kind='crate', at='14,4'},
  },
  areas = {
    hangar = {                               -- tile 19A, pit squares included
      '6,7', '7,7', '8,7', '9,7', '10,7', '11,7',
      '6,8', '7,8', '8,8', '9,8', '10,8', '11,8',
      '6,9', '7,9', '8,9', '9,9', '10,9', '11,9',
      '6,10', '7,10', '8,10', '9,10', '10,10', '11,10',
      '6,11', '7,11', '8,11', '9,11', '10,11', '11,11',
      '6,12', '7,12', '8,12', '9,12', '10,12', '11,12',
    },
  },
  tiles = {'05A', '07A', '10A', '18A', '19A', '22A', '23A', '27A', '28A', '33A', '39A'}, -- as the guide lists them
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 12.12, z 15.98, square 3.900, turn 180?, 2 of 2 markers matched with no mirror. Only two markers were matched, so a half turn fits as well as the true one and the origin lands well off the table centre: treat it as unknown until checked live. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, data core token and crates sit.",
}

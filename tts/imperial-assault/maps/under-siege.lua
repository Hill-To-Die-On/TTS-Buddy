-- Under Siege, the Core campaign's first story mission after an Imperial win in Aftermath: its playable grid in Buddy's
-- map format (maps/FORMAT.md). Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign
-- Guide (guide page 26), by laying a square grid over the scan: square 1,1's corner at page pixel 157,572, one square
-- 133.2 pixels, 18 columns by 19 rows (the yellow point's tile at column 18 runs into the page's edge). Only
-- coordinates and our own labels are here.
--
-- A walled compound in the south-west, jungle to the north and east. Walls measured by edge darkness and checked by eye:
-- on this scan walls measure 58 to 68 and open joins inside the compound 85 and more (jungle seams 70 to 90). The
-- compound is closed to the jungle except at its north and east doors; inside, the corridor 6,12 to 7,15 and the
-- junction's south arm are walled from the east room (64 to 68), the junction's east arm is walled from it too (62),
-- and the crate alcove at 9,15 is walled from the south room (60).
-- The heroes deploy in any interior space, so there is no entrance: reachFrom names the junction's centre.
-- The capture-site tokens are printed over the corners of four squares; each is put on the square it overlaps most
-- that a figure can stand on (the east room's falls on the blocking console at 9,13, so it goes to 10,13). Unsure.
-- The E-Web Engineer's long token covers 12,4 and 13,4; its figure is drawn on 13,4.
--
-- North is the top of the guide's map. The mod's own 3D model fits this grid offline (see alignment).
local function block(x1, y1, x2, y2, out)
  out = out or {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end
local junction = {'6,8', '7,8'}; block(5, 9, 8, 10, junction); junction[#junction+1] = '6,11'; junction[#junction+1] = '7,11'

IAMap.define{
  id = 'under-siege', name = 'Under Siege', mission = 'under-siege',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 133.2 page pixels a square and read square by square; walls measured by edge darkness and checked by eye',
  source = 'Core Campaign Guide, page 26, read 12 November 2026',
  rows = {
    '###....###########',   -- 1: the north-west jungle (02A, 4,1 to 7,6); stairs at 4,1 to 5,1 with the yellow point on 4,1
    '###...b###########',   -- 2: a rock (blocking) at 7,2
    '###..........d####',   -- 3: the jungle strip (12A, 8,3 to 11,4); 17A at 12,3 to 15,6 with water at 14,3, 14,4, 15,4
    '###.b........dd###',   -- 4: a rock at 5,4; the green point at 14,4
    '###....####....###',   -- 5
    '###....#####...###',   -- 6: stairs at 4,6 to 5,6
    '#####..####......#',   -- 7: the grated jungle outside the north door (6,7 to 7,7); the clearing (01A, 12,7 to 17,12)
    '....#..####......#',   -- 8: the north-west room (1,8 to 4,11); the junction's north arm (6,8 to 7,8)
    '..b...b...........',   -- 9: consoles at 3,9 and 7,9; the junction (5,9 to 8,10), 31A (9,9 to 10,10), the east door
    '.............b....',   -- 10: jungle outside the east door at 11,9 to 11,10; the yellow point's tile at 18,9 to 18,10
    '....#.......b.bb.#',   -- 11: the east room (8,11 to 11,14); wreckage in the clearing
    '#..##...b........#',   -- 12: the west corridor (2,12 to 3,15); the corridor 6,12 to 7,15
    '#..#....b..#######',   -- 13: the red point's alcove at 5,13 to 5,14
    '#..#.......#######',   -- 14
    '#..##..#..########',   -- 15: crates at 6,15 and 9,15; the south door under 6,15 to 7,15
    '#........#########',   -- 16: 32A at 2,16 to 3,17; the south room (4,16 to 9,19)
    '#........#########',   -- 17
    '###......#########',   -- 18
    '###.b.b..#########',   -- 19: two pods (blocking) at 5,19 and 7,19
  },
  walls = {
    '7,11 E', '7,12 E', '7,13 E', '7,14 E',   -- the junction's south arm and the corridor against the east room
    '8,10 S',                                 -- the junction's east arm against the east room
    '11,10 S', '11,11 E', '11,12 E',          -- the east room against the jungle
    '9,15 S',                                 -- the crate alcove against the south room
  },
  impassable = {'4,1 S', '5,1 S', '4,5 S', '5,5 S'}, -- the edges of the 02A stairs
  doors = {
    {id='north-door', at={'6,7 S', '7,7 S'}},
    {id='west-door', at={'4,9 E', '4,10 E'}},
    {id='east-door', at={'10,9 E', '10,10 E'}},
    {id='south-door', at={'6,15 S', '7,15 S'}},
  },
  reachFrom = '6,10',
  points = {
    {kind='deployment', id='yellow-nw', colour='yellow', at='4,1'},
    {kind='deployment', id='yellow-east', colour='yellow', at='18,10'},
    {kind='deployment', id='green', colour='green', at='14,4'},
    {kind='deployment', id='red', colour='red', at='5,13'},
    {kind='token', id='site-nw', colour='red', at='2,10'},
    {kind='token', id='site-junction', colour='blue', at='6,10'},
    {kind='token', id='site-east', colour='yellow', at='10,13'},
    {kind='token', id='site-west', colour='green', at='2,14'},
    {kind='token', id='site-south', colour='red', at='7,18'},
    {kind='crate', at='1,8'},
    {kind='crate', at='6,15'},
    {kind='crate', at='9,15'},
    {kind='crate', at='2,17'},
  },
  areas = {                                   -- the five tiles that hold a capture site
    ['nw-room'] = block(1, 8, 4, 11),
    junction = junction,                      -- tile 28A
    ['east-room'] = block(8, 11, 11, 14),     -- tile 22A
    ['west-corridor'] = block(2, 12, 3, 15),
    ['south-room'] = block(4, 16, 9, 19),     -- tile 20A
  },
  tiles = {'01A', '02A', '07A', '12A', '18A', '20A', '22A', '23A', '26A', '29A', '30A', '31A', '32A', '36A', '36A', '39A', '39A'},
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 2.50, z 0.83, square 3.350, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors and tokens sit.",
}

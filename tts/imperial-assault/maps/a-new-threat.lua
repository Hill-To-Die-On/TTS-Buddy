-- A New Threat, the Core campaign's first story mission after a Rebel win in Aftermath: its playable grid in Buddy's
-- map format (maps/FORMAT.md). Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign
-- Guide (guide page 24), by laying a square grid over the scan: square 1,1's corner at page pixel 182,545, one square
-- 129 pixels, 15 columns by 19 rows. Only coordinates and our own labels are here.
--
-- Three buildings stand in a jungle: a north-west complex (tiles 25B, 28B, 31B, 32B, 35B, 36B), a small east room (33B)
-- and a south room (22B with a 36B alcove), each reached only through its door; the rest is jungle (01A, 02A, 04A,
-- 05A, 07A, 10A, 12A, 14A, 17A, 38B). Edge darkness does not help on this scan: every tile boundary prints dark (open
-- jungle seams measure 62 to 67, the same as building walls), so walls were set by the tiles' art and the mission:
-- every edge between a building square and a jungle square is a wall except at a door (the doors are locked to Rebel
-- figures, which only matters if they are the way in), and jungle tiles join each other openly. Inside the complex the
-- crate's nook at 4,3 has black lines on its west and south sides (63 and 69 against 90 and more elsewhere inside).
-- Terrain: solid red squares are blocking (wreckage, rocks); the 02A stairs have a dashed red line along one side
-- (impassable edges); blue outlines are difficult (water); a red L along a shelf in the south room is a blocking edge.
-- Unsure (sure = medium): whether any jungle seam hides a wall the art does not show, and whether the stair squares
-- themselves are meant to be entered.
--
-- North is the top of the guide's map. The mod's own 3D model fits this grid offline (see alignment).
local function block(x1, y1, x2, y2, out)
  out = out or {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end
local north = block(2, 1, 6, 2); block(1, 3, 6, 3, north); block(1, 4, 7, 5, north); block(1, 6, 3, 6, north); block(2, 7, 3, 7, north)
local south = block(8, 16, 11, 19); south[#south+1] = '12,17'; south[#south+1] = '12,18'

IAMap.define{
  id = 'a-new-threat', name = 'A New Threat', mission = 'a-new-threat',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 129 page pixels a square and read square by square; walls from the tiles\' art, building against jungle',
  source = 'Core Campaign Guide, page 24, read 12 November 2026',
  rows = {
    '#.....#########',   -- 1: the complex's north rooms (32B at 2,1 to 3,2; 28B at 4,1 to 6,3)
    '#.....#########',   -- 2
    '......#########',   -- 3: the hall (25B, 1,3 to 3,6); a crate at 4,3
    '...........####',   -- 4: 31B (4,4 to 6,5) and 35B (7,4 to 7,5) then the north door and jungle (38B, 14A)
    '...........####',   -- 5
    '.............##',   -- 6: the big jungle tiles 01A (4,6 to 9,11) and 02A (10,6 to 13,11); stairs at 12,6 to 13,6
    '#...bb.b.....##',   -- 7: 36B at 2,7 to 3,7; wreckage (blocking) at 5,7, 6,7 and 8,7
    '#.....b....b...',   -- 8: the entrance at 6,8; the east room (33B) at 14,8 to 15,9
    '#..............',   -- 9
    '#........b.....',   -- 10: the east door under the east room; jungle 38B at 14,10 to 15,11
    '#..............',   -- 11: stairs at 12,11 to 13,11
    '#..#d..........',   -- 12: water (05A) from 5,12; 04A at 9,12 to 12,15; 10A at 13,12 to 15,14
    '#..#dd...dd....',   -- 13
    '#..#ddd..db....',   -- 14
    '#....dd.....###',   -- 15
    '#....##....####',   -- 16: the south room (22B) at 8,16 to 11,19
    '#dd.........###',   -- 17: water at 2,17 to 3,18; 38B at 6,17 to 7,18 then the south door; 36B at 12,17 to 12,18
    '##d.........###',   -- 18
    '#######....####',   -- 19
  },
  walls = {
    '3,3 E', '4,3 S',                               -- the crate's nook in 28B
    '3,6 E', '3,7 E', '2,7 S', '3,7 S',             -- the complex's hall and 36B against the jungle
    '4,5 S', '5,5 S', '6,5 S', '7,5 S',             -- 31B and 35B against 01A
    '13,8 E', '13,9 E',                             -- the east room against 02A
    '8,15 S', '9,15 S', '10,15 S', '11,15 S',       -- the south room against 05A and 04A
  },
  impassable = {'12,6 S', '13,6 S', '12,10 S', '13,10 S'}, -- the edges of the 02A stairs
  blocked = {'9,17 E', '9,17 S', '10,17 S'},          -- the shelf round the crate in the south room
  doors = {
    {id='north-door', at={'7,4 E', '7,5 E'}},
    {id='east-door', at={'14,9 S', '15,9 S'}},
    {id='south-door', at={'7,17 E', '7,18 E'}},
  },
  points = {
    {kind='entrance', at='6,8'},
    {kind='deployment', id='green-ne', colour='green', at='11,4'},
    {kind='deployment', id='green-south', colour='green', at='11,15'},
    {kind='deployment', id='green-sw', colour='green', at='2,16'},
    {kind='deployment', id='yellow', colour='yellow', at='2,8'},
    {kind='terminal', id='terminal-1', at='2,6'},     -- the face-down coloured terminals are placed on these three
    {kind='terminal', id='terminal-2', at='15,8'},
    {kind='terminal', id='terminal-3', at='11,18'},
    {kind='crate', at='4,3'},
    {kind='crate', at='7,6'},
    {kind='crate', at='15,14'},
    {kind='crate', at='10,17'},
  },
  areas = {
    ['north-building'] = north,                       -- 25B, 28B, 31B, 32B, 35B, 36B
    ['east-room'] = block(14, 8, 15, 9),              -- 33B
    ['south-building'] = south,                       -- 22B and its 36B alcove
  },
  tiles = {'01A', '02A', '04A', '05A', '07A', '10A', '12A', '14A', '14A', '17A', '22B', '25B', '28B', '31B', '32B', '33B', '35B', '36B', '36B', '38B', '38B', '38B'},
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 2.09, z -0.09, square 3.400, turn 0, 8 of 8 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors and terminals sit.",
}

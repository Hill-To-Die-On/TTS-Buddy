-- Desperate Hour, the Core Set campaign's Imperial finale: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 42), by
-- laying a square grid over the scan. The map is large (17 tiles), so its squares are smaller on the page than on a
-- one-page map: square 1,1's top-left corner is at page pixel 280,656, and one square is 128.8 pixels across and
-- 129.3 down; checked against tile corners and the printed square lines in every quadrant (a first try at 127 drifted
-- by a fifth of a square across the base). The board fills 17 columns by 19 rows.
--
-- It uses the same tiles as Last Stand (maps/last-stand.lua), laid out the same way: the squares, terrain, walls and
-- red edges match square for square, and the edge darkness readings of the two scans agree edge for edge (outdoor
-- walls 58 to 68, outdoor seams and floor 85 to 135; indoor walls read by eye, as the base's floor art is dark). What
-- differs is the doors, the points, the figures and the named areas. Two joins that hold doors in Last Stand are open
-- puzzle seams here (the room above the hall and the hall; the Command Center tile and the Medical Center tile), and
-- the Reception Chamber tile's join with the Command Center tile is open here too. Only coordinates and our own
-- labels are here.
--
-- Unsure: the wall at 13,8 E (as in Last Stand). The guide's pointer for the Clearing runs to tile 06B; its squares
-- are read from the tile seams. North is the top of the guide's map. Its place on the mod's table: see alignment.
local function block(x1, y1, x2, y2, skip)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do
    local at = x..','..y
    if not (skip and skip[at]) then out[#out+1] = at end
  end end
  return out
end

IAMap.define{
  id = 'desperate-hour', name = 'Desperate Hour', mission = 'desperate-hour',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; desert walls measured by edge darkness, indoor walls by eye; terrain checked against Last Stand, which uses the same layout',
  source = 'Core Campaign Guide, page 42, read 12 November 2026',
  rows = {
    '#....############', -- 1: the north-west desert tile (05B)
    '#..b.....########', -- 2: a hatch (blocking) at 4,2
    '#........########', -- 3
    '#........########', -- 4: a red point at 8,4
    '....#...#########', -- 5: the Canyon (02B) from row 5; the Clearing's crate at 6,5
    '......b.##.....##', -- 6: a red-boxed object (blocking) at 7,6; the Warehouse from column 11
    '........#......##', -- 7
    '........#......##', -- 8: a red point at 1,8
    '..bb#...#...#..##', -- 9: a crate at 2,9 beside a stack of crates (blocking); a crate at 12,9
    '....#.d..........', -- 10: scrap (difficult) at 7,10; the Hangar (19A) from column 12
    '#####............', -- 11
    '########.........', -- 12: a green point at 9,12; the yellow point at 17,12
    '########....xx...', -- 13: the Hangar's pit (impassable)
    '########....xx...', -- 14
    '#######..........', -- 15: the room with the entrance (23A) at columns 8 to 11, rows 15 to 18
    '#######.b........', -- 16: a red-boxed console (blocking) at 9,16
    '#######..........', -- 17: the Rebel entrance at 9,17
    '#######..........', -- 18
    '###########.b.b..', -- 19: two red-boxed machines (blocking) beside the crate at 14,19; a green point at 16,19
  },
  walls = {
    '2,4 S', '5,4 E', '7,4 E', '8,4 S', '4,6 E', '8,8 S', -- desert tile edges, as in Last Stand
    '11,10 E', '11,11 E', '12,9 S',            -- the Warehouse's lower room and crate square against the Hangar
    '13,8 E',                                  -- the Warehouse tile against the room north of the Hangar (sure: medium)
    '9,11 S', '10,11 S', '11,11 S',            -- the north side of the room west of the Hangar (28A)
    '11,14 E', '11,14 S',                      -- that room against the Hangar and the entrance room
    '11,15 E', '11,18 E',                      -- the entrance room against the Hangar and the room south of it
    '12,15 S', '13,15 S', '16,15 S', '17,15 S', -- the Hangar against the room south of it (its door is at 14 and 15)
  },
  impassable = {
    '3,1 E', '2,4 E',
    '2,6 E', '2,6 S', '1,7 E', '1,8 E', '1,9 E', '4,6 S',
    '6,5 S', '6,7 S', '7,7 S', '5,8 E',
  },
  doors = {
    {id='warehouse-west', at={'9,10 E', '9,11 E'}},   -- from the desert into the Warehouse's lower room
    {id='warehouse-inner', at={'13,6 E', '13,7 E'}},  -- inside the Warehouse, into its east room
    {id='hangar-west', at={'11,12 E', '11,13 E'}},    -- a door to the Hangar, from the room west of it
    {id='hangar-south', at={'14,15 S', '15,15 S'}},   -- a door to the Hangar, from the room south of it
  },
  points = {
    {kind='entrance', at='9,17'},
    {kind='deployment', id='red-1', colour='red', at='1,8'},
    {kind='deployment', id='red-2', colour='red', at='8,4'},
    {kind='deployment', id='yellow', colour='yellow', at='17,12'},
    {kind='deployment', id='green-1', colour='green', at='9,12'},
    {kind='deployment', id='green-2', colour='green', at='16,19'},
    {kind='crate', at='2,9'},
    {kind='crate', at='6,5'},
    {kind='crate', at='12,9'},
    {kind='crate', at='14,19'},
  },
  areas = {
    canyon = block(1, 5, 4, 10, {['3,9']=true, ['4,9']=true}),                    -- tile 02B, less its crate stack
    clearing = {'6,5', '7,5', '8,5', '5,6', '6,6', '8,6', '5,7', '6,7', '7,7', '8,7', '5,8', '6,8', '7,8', '8,8'}, -- tile 06B, less its blocking object
    warehouse = block(10, 6, 13, 9, {['10,6']=true, ['13,9']=true}),              -- tile 24B
    hangar = block(12, 10, 17, 15, {['13,13']=true, ['14,13']=true, ['13,14']=true, ['14,14']=true}), -- tile 19A, less its pit
  },
  tiles = {'02B', '05B', '06B', '10B', '13B', '14B', '17B', '18B', '19A', '20A', '23A', '24B', '28A', '32B', '32B', '37B', '39B'},
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -3.10, z 0.04, square 3.300, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it.",
}

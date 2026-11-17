-- Last Stand, the Core Set campaign's Rebel finale: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 40), by
-- laying a square grid over the scan. The map is large (17 tiles), so its squares are smaller on the page than on a
-- one-page map: square 1,1's top-left corner is at page pixel 325,536, and one square is 126.6 pixels across and
-- 127.1 down (the scan is stretched a little vertically); checked against tile corners and the printed square lines in
-- all four quadrants. The board fills 17 columns by 19 rows: the desert to the west and north, the base to the east.
--
-- Walls are the black lines along tile boundaries; grey puzzle-shaped joins are open seams. Edge darkness (0 to 255,
-- the darkest band across each edge): outdoor walls measured 61 to 68 and outdoor seams and floor 85 to 125, so the
-- desert walls are sure. The base's floor art is dark (58 to 95 on open floor), so indoor walls were read by eye on
-- zoomed crops without the grid overlay; door tokens measured 101 to 116. Red dashed lines on one edge are listed as
-- impassable edges; solid red boxes are blocking squares; the pit in the hall has a dashed red border (impassable).
-- Desperate Hour (maps/desperate-hour.lua) uses the same tiles laid out the same way, and its darkness readings agree
-- edge for edge with these, which supports the alignment. Only coordinates and our own labels are here.
--
-- Unsure: the wall at 13,8 E (the Warehouse tile's edge beside the room above the hall's north door; it looks dark
-- but could be a straight seam); the E-Web Engineer's token is drawn as a long oval over 2,8 and 3,8 (see the
-- mission). North is the top of the guide's map. Its place on the mod's table: see alignment.
local function block(x1, y1, x2, y2, skip)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do
    local at = x..','..y
    if not (skip and skip[at]) then out[#out+1] = at end
  end end
  return out
end

IAMap.define{
  id = 'last-stand', name = 'Last Stand', mission = 'last-stand',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; desert walls measured by edge darkness, indoor walls by eye',
  source = 'Core Campaign Guide, page 40, read 12 November 2026',
  rows = {
    '#....############', -- 1: the north-west desert tile (05B)
    '#..b.....########', -- 2: a hatch (blocking) at 4,2; the north desert (13B, 14B) from column 6
    '#........########', -- 3
    '#........########', -- 4: the Rebel entrance at 8,4
    '....#...#########', -- 5: the Canyon tile (02B) from row 5; 5,5 is not on the board; the stairs at 8,5
    '......b.##.....##', -- 6: a red-boxed object (blocking) at 7,6; the Warehouse from column 11
    '........#......##', -- 7: a green point at 1,7; a blue point at 8,7
    '........#......##', -- 8: the E-Web token over 2,8 and 3,8
    '..bb#...#...#..##', -- 9: a crate at 2,9 beside a stack of crates (blocking); the Warehouse's crate at 12,9; the room above the hall at 14,9 and 15,9
    '....#.d..........', -- 10: scrap (difficult) at 7,10; the small tile at column 9 with the first door on its east; the hall (19A) from column 12
    '#####............', -- 11
    '########.........', -- 12: the Reception Chamber (28A) at columns 9 to 11
    '########....xx...', -- 13: the pit (impassable) at 13,13 to 14,14
    '########....xx...', -- 14
    '#######..........', -- 15: the Command Center (23A) at columns 8 to 11, rows 15 to 18
    '#######.b........', -- 16: a red-boxed console (blocking) at 9,16; the red point at 10,16; the Medical Center (20A) from column 12
    '#######..........', -- 17
    '#######..........', -- 18: a crate at 9,18
    '###########.b.b..', -- 19: two red-boxed machines (blocking) beside the crate at 14,19
  },
  walls = {
    '2,4 S',                                   -- the north-west tile against the Canyon tile (only the puzzle join at 3 and 4 is open)
    '5,4 E', '7,4 E', '8,4 S',                 -- round the entrance's tile and the one west of it
    '4,6 E',                                   -- the Canyon tile against the middle tile above the puzzle join
    '8,8 S',                                   -- the stairs against the tile south of them
    '11,10 E', '11,11 E', '12,9 S',            -- the Warehouse's lower room and crate square against the hall
    '13,8 E',                                  -- the Warehouse tile against the room north of the hall's door (sure: medium)
    '9,11 S', '10,11 S', '11,11 S',            -- the Reception Chamber's north side
    '11,14 E', '11,14 S',                      -- the Reception Chamber against the hall and the Command Center (its seam with the hall is open in rows 12 and 13)
    '11,15 E', '11,18 E',                      -- the Command Center against the hall and the Medical Center, either side of the medical door
    '12,15 S', '13,15 S', '16,15 S', '17,15 S', -- the hall against the Medical Center (the puzzle join at 14 and 15 is open)
  },
  impassable = {
    '3,1 E', '2,4 E',                          -- ledges in the north-west tile
    '2,6 E', '2,6 S', '1,7 E', '1,8 E', '1,9 E', '4,6 S', -- the Canyon's ridges
    '6,5 S', '6,7 S', '7,7 S', '5,8 E',        -- ledges in the middle tile
  },
  doors = {
    {id='first-door', at={'9,10 E', '9,11 E'}},      -- into the Warehouse's lower room, beside a green point
    {id='second-door', at={'14,9 S', '15,9 S'}},     -- from the room above into the hall, beside a blue point
    {id='reception-door', at={'9,14 S', '10,14 S'}}, -- Reception Chamber to Command Center
    {id='medical-door', at={'11,16 E', '11,17 E'}},  -- Command Center to Medical Center
  },
  points = {
    {kind='entrance', at='8,4'},
    {kind='deployment', id='green-1', colour='green', at='1,7'},
    {kind='deployment', id='green-2', colour='green', at='9,10'},
    {kind='deployment', id='blue-1', colour='blue', at='8,7'},
    {kind='deployment', id='blue-2', colour='blue', at='15,9'},
    {kind='deployment', id='yellow-1', colour='yellow', at='17,15'},
    {kind='deployment', id='yellow-2', colour='yellow', at='17,19'},
    {kind='deployment', id='red', colour='red', at='10,16'},
    {kind='crate', at='2,9'},
    {kind='crate', at='12,9'},
    {kind='crate', at='9,18'},
    {kind='crate', at='14,19'},
  },
  areas = {
    warehouse = block(10, 6, 13, 9, {['10,6']=true, ['13,9']=true}),              -- tile 24B
    ['reception-chamber'] = block(9, 12, 11, 14),                                 -- tile 28A
    ['command-center'] = block(8, 15, 11, 18, {['9,16']=true}),                   -- tile 23A, less its blocking console
    ['medical-center'] = block(12, 16, 17, 19, {['13,19']=true, ['15,19']=true}), -- tile 20A, less its blocking machines
  },
  tiles = {'02B', '05B', '06B', '10B', '13B', '14B', '17B', '18B', '19A', '20A', '23A', '24B', '28A', '32B', '32B', '37B', '39B'},
  -- Where the guide's labels put them: 05B 2,1 to 5,4; 13B and 14B 6,2 to 9,3; 17B 6,4 to 7,4; 18B 8,4 to 9,4; 02B 1,5 to
  -- 4,10; 06B the middle and the stairs (6,5 to 8,5 and 5,6 to 8,8); 10B 6,9 to 8,11; 39B 9,10 to 9,11; 24B the
  -- Warehouse; 32B 14,6 to 15,8 (sure: low) and 10,10 to 11,11; 37B the room above the hall (14,9 to 15,9); 19A the hall 12,10 to 17,15.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -3.10, z 0.04, square 3.300, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it.",
}

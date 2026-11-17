-- Imperial Hospitality, a Core Set campaign story mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 28), by
-- laying a square grid over the scan: square 1,1's top-left corner sits at about 322,692 on the page and one square is
-- about 143 pixels; the board fills 15 columns by 14 rows. Walls are where the tiles' dark borders meet flat (no puzzle
-- tab); openings are the two squares either side of a tab. Edge darkness measured walls at about 61 to 67 on a 0 to 255
-- scale, but this map's floor is dark everywhere (many open edges measure 70 to 90), so every join between two tiles
-- was also checked by eye on zoomed crops. Only coordinates and our own labels are here.
--
-- Unsure: the consoles in the middle control room and the beds in the south-east room carry no red border, so they
-- are read as open floor. The two pods on the south-east room's south row have solid red borders: blocking.
local function block(x1, y1, x2, y2, skip)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do local at = x..','..y; if at~=skip then out[#out+1] = at end end end
  return out
end

IAMap.define{
  id = 'imperial-hospitality', name = 'Imperial Hospitality', mission = 'imperial-hospitality',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; tile joins checked by eye and by edge darkness',
  source = 'Core Campaign Guide, page 28, read 12 November 2026',
  rows = {
    '#............##',   -- 1: the Data Center (2 to 5), the control room (6 to 10), the north-east room (11 to 13)
    '#..b.........##',   -- 2: a blocking console in the Data Center at 4,2
    '#............##',   -- 3: the terminal at 2,3
    '#.........#..##',   -- 4: the north-east room ends at row 3; the red corridor starts at 12,4
    '##...#..###..##',   -- 5: the west room (3 to 5), the central corridor (7 to 8), the red corridor (12 to 13)
    '##......#....##',   -- 6: the west room widens to column 6; the Cell at 10,6 to 11,7
    '##......#....##',   -- 7
    '###.....###..##',   -- 8: the west room's south row (4 to 6)
    '######..###..##',   -- 9
    '#....#..###..##',   -- 10: the south-west room (2 to 5) starts
    '...............',   -- 11: the entrance alcove at 1,11 to 1,12; the lower central room (6 to 9); the south-east room (10 to 15)
    '..bb...........',   -- 12: a blocking bench in the south-west room at 3,12 and 4,12
    '#..............',   -- 13
    '#########.b.b..',   -- 14: the south-east room's south row, with two blocking pods
  },
  walls = {
    '5,1 E', '5,4 E',          -- the Data Center against the control room, either side of its east door
    '5,4 S',                   -- the Data Center against the west room, east of its south door
    '10,3 E',                  -- the control room against the north-east room (rows 1 and 2 open)
    '6,6 E',                   -- the west room's north-east nook against the central corridor (rows 7 and 8 open)
    '5,13 E',                  -- the south-west room against the lower central room (rows 11 and 12 open)
    '9,13 E',                  -- the lower central room against the south-east room (rows 11 and 12 open)
  },
  doors = {
    {id='data-center-east', at={'5,2 E', '5,3 E'}},   -- the Data Center to the control room
    {id='data-center-south', at={'3,4 S', '4,4 S'}},  -- the Data Center to the west room
    {id='cell-door', at={'11,6 E', '11,7 E'}},        -- the Cell to the red corridor
  },
  points = {
    {kind='entrance', at='1,11'},
    {kind='deployment', id='green-1', colour='green', at='3,7'},
    {kind='deployment', id='green-2', colour='green', at='15,14'},
    {kind='deployment', id='red-1', colour='red', at='6,1'},
    {kind='deployment', id='red-2', colour='red', at='11,1'},
    {kind='terminal', id='terminal', at='2,3'},
    {kind='token', id='captive', colour='blue', at='10,6'},   -- the Rebel mission token in the Cell
    {kind='crate', at='13,1'},
    {kind='crate', at='10,4'},
    {kind='crate', at='3,6'},
    {kind='crate', at='6,13'},
  },
  areas = {
    ['data-center'] = block(2, 1, 5, 4, '4,2'),  -- tile 23A, less its blocking square
    cell = block(10, 6, 11, 7),                   -- tile 33A
  },
  tiles = {'20A', '21A', '22A', '23A', '24A', '25A', '27A', '28A', '29A', '33A', '35A', '35A', '36A'}, -- as the guide lists them
  -- Where the guide's labels put some of them: 23A the Data Center, 24A the west room, 35A and 25A the central
  -- corridor, 27A the red corridor, 33A the Cell, 22A the south-west room, 36A the entrance alcove, 25A the lower
  -- central room, 20A the south-east room.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 0.15, z -1.01, square 4.300, turn 0, 5 of 5 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, terminal and crates sit.",
}

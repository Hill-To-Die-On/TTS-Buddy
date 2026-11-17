-- Wanted, a story mission of the Core campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 23). The
-- page scan was gridded by finding the period and phase of its edge strength, then checked against the map's outline:
-- one square is 116 pixels there, with square edges at page x = 260 + 116k and y = 484 + 116k, and the board fills 12
-- columns by 10 rows. Each square was then read by eye on the gridded scan, and the seams between rooms on closer
-- crops. Walls are tile edges with no jigsaw connector, which show as a dark line on the scan (about 55 to 62 on a 0 to
-- 255 scale, against 85 to 105 for the connected seams). Only coordinates and our own labels are here.
--
-- Cross-checked square by square on 12 November 2026 by a second reader, on new gridded crops of the same scan
-- (mission-reads/crops/wanted-x-*.png), with every grid edge scanned for strongly red pixels. Nothing needed moving.
-- The three walls marked medium were settled from the printed wall art: each tile opening is two squares wide and
-- framed by bulkhead blocks, and the squares beyond the frame have a wall border on both tiles. The big window
-- (6,7 to 7,8), the round tables and the long light bar along the row 9 to 10 line in the entrance room, and the gold
-- piping along the 10 to 11 line in the Office, carry no red or blue outline, so they are open floor.
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment below.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end
local office = {'10,7', '11,7', '12,7'}
for _, sq in ipairs(block(9, 8, 12, 9)) do office[#office+1] = sq end
for _, sq in ipairs({'9,10', '10,10', '11,10'}) do office[#office+1] = sq end

IAMap.define{
  id = 'wanted', name = 'Wanted', mission = 'wanted',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 116 pixels a square and read square by square; walls also measured by edge darkness; cross-checked square by square on 12 November 2026 from the printed wall art and a red-pixel scan of every edge',
  source = 'Core Campaign Guide, page 23, read 12 November 2026',
  rows = {
    '..#######...',   -- 1: the west corridor (1 and 2) and the north-east room (10 to 12)
    '..#..####...',   -- 2: the north pocket (4 and 5) with the green point
    '..#..#......',   -- 3: the Store Room (7 to 10) and the east corridor (11 and 12) start
    '...b........',   -- 4: the cross-shaped room's west arm (3 to 6); a wreck blocks 4,4
    '............',   -- 5
    '..#..#......',   -- 6: the cross room's south arm (4 and 5)
    '.......##...',   -- 7: the entrance room (3 to 7); the Office starts at 10
    '.......#....',   -- 8: the Office reaches 9
    '............',   -- 9: a short corridor at 8 joins the entrance room to the Office
    '##.........#',   -- 10: the west corridor ends at row 9; the Office's south row stops at 11
  },
  walls = {
    '10,2 S',            -- the north-east room against the Store Room
    '10,3 E', '10,6 E',  -- the Store Room's east side either side of its two-square opening (rows 4 and 5); confirmed
                         -- 12 Nov: the bulkhead blocks frame rows 4 and 5 only
    '7,6 S', '10,6 S',   -- the Store Room's south side, against the entrance room and the Office
    '2,7 E',             -- the west corridor against the entrance room's north row; confirmed 12 Nov: the corridor's
                         -- wall border runs on down from row 6, and the entrance room's opening (rows 8 and 9) is
                         -- framed by a bulkhead block in 3,7
  },
  blocked = {'8,4 E', '8,4 S', '9,4 S'},  -- the Store Room's partition (solid red lines on those edges)
  doors = {
    {id='store-door', at={'6,4 E', '6,5 E'}},    -- two squares wide, from the cross room into the Store Room
    {id='exit-door', at={'11,2 S', '12,2 S'}},   -- two squares wide, across the north end of the east corridor
    {id='office-door', at={'7,9 E', '7,10 E'}},  -- two squares wide, from the entrance room to the corridor at 8
  },
  points = {
    {kind='entrance', at='5,8'},
    {kind='deployment', id='green', colour='green', at='5,2'},
    {kind='deployment', id='yellow', colour='yellow', at='9,6'},
    {kind='deployment', id='red', colour='red', at='12,9'},
    {kind='terminal', id='terminal', at='11,9'},
    {kind='token', id='barricade-1', colour='red', at='11,3'},  -- the two sit side by side, so numbered west to east
    {kind='token', id='barricade-2', colour='red', at='12,3'},
    {kind='token', id='exit', colour='green', at='11,1'},
    {kind='crate', at='2,3'},
    {kind='crate', at='12,8'},
  },
  areas = {
    ['store-room'] = block(7, 3, 10, 6),  -- tile 22B
    office = office,                      -- tile 24B; the corridor at 8,9 and 8,10 (35B) is left out
  },
  tiles = {'21B', '22B', '24B', '26B', '27B', '29B', '32B', '32B', '35B', '36B', '36B', '36B'}, -- as the guide lists them
  -- Where the guide's labels put some of them: 26B the cross room, 22B the Store Room, 36B the north pocket (4,2 to
  -- 5,2), the north-east room's west column (10,1 to 10,2) and the west corridor's north end (1,1 to 2,1), 32B the
  -- rest of the north-east room and the west corridor's south end (1,8 to 2,9), 27B the west corridor between them
  -- (rows 2 to 7), 21B the entrance room, 35B the corridor at 8,9 to 8,10, 24B the Office. That leaves 29B for the
  -- east corridor (11,3 to 12,6), whose label is hidden under the barricade tokens.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -2.59, z -0.74, square 5.236, turn 0, 3 of 3 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, crates, terminal and points sit.",
}

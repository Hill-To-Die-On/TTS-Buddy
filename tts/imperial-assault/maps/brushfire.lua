-- Brushfire, a red side mission of the Core Set campaign (Fenn Signis): its playable grid in Buddy's map format
-- (maps/FORMAT.md). Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (page 6),
-- by laying a square grid over the scan: in the map crop (page pixels 200 to 1720 across, 460 to 1610 down) one square
-- is about 98.3 pixels across and 101.2 down, the first column starting at x 20 and the first row at y 22, and every
-- tile edge falls on a grid line. The board fills 15 columns by 11 rows. Only coordinates and our own labels are here.
--
-- An outdoor forest map: no walls are drawn on it. Terrain is the guide's own marking: solid red outlines (blocking),
-- blue outlines (difficult) and dotted red lines (impassable edges). The seams between forest tiles are taken as open.
-- UNSURE: a few seams show no jigsaw connector, which on a physical tile can mean a flat, walled edge: 5,6 to 5,9 E (the
-- west field against the column south of the big tree) and 11,6 to 11,7 E (the AT-ST's tile against the south-east
-- pool tile). They are left open here; check them against the physical tiles or a live load.
--
-- North is the top of the guide's map. The mod's own model of this map has not been lined up with the grid.
IAMap.define{
  id = 'brushfire', name = 'Brushfire', mission = 'brushfire',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; tile seams checked by edge darkness, which does not tell walls from seams on this page',
  source = 'Core Campaign Guide, page 6, read 12 November 2026',
  rows = {
    '#....##########',   -- 1: the ruins tile's north row; stones at 2,1 and 3,1; a yellow explosive at 5,1
    '#...b....##.ddd',   -- 2: a rock (blocking) at 5,2; green point 7,2; crate 12,2; the north-east pool from 13,2; blue explosive 15,2
    '#...........ddd',   -- 3: the probe droid at 3,3; the big tree's roots round 7,3 to 9,4 (art only)
    '#.b..........dd',   -- 4: a rock (blocking) at 3,4; red explosive 9,4; the E-Web at 14,4 in the pool
    '#.............d',   -- 5: crate 9,5; the pool's tail at 15,5
    '#..............',   -- 6: stones at 2,6 and 3,6, yellow explosive 2,6; the AT-ST from 8,6
    '##.......dd.db.',   -- 7: the AT-ST's pool at 10,7 and 11,7 (red explosive 11,7); the south-east pool 13,7; a wreck (blocking) 14,7
    '.........d#.dd.',   -- 8: the entrance at 1,8; the pool at 10,8; the south-east pool 13,8 and 14,8
    '.......####....',   -- 9: crate 5,9; the officer at 12,9; green point 15,9
    '#####.........#',   -- 10: the south strip; blue explosive 9,10
    '#####.........#',   -- 11: crate 6,11; green point 8,11
  },
  impassable = {
    '2,1 S', '3,1 S',    -- dotted red line under the ruined stones on the north edge
    '2,6 N', '3,6 N',    -- and over the stones on the ruins tile's south row
  },
  points = {
    {kind='entrance', at='1,8'},
    {kind='deployment', id='green-1', colour='green', at='7,2'},
    {kind='deployment', id='green-2', colour='green', at='15,9'},
    {kind='deployment', id='green-3', colour='green', at='8,11'},
    {kind='token', id='explosive-yellow-1', colour='yellow', at='5,1'},
    {kind='token', id='explosive-yellow-2', colour='yellow', at='2,6'},
    {kind='token', id='explosive-red-1', colour='red', at='9,4'},
    {kind='token', id='explosive-red-2', colour='red', at='11,7'},
    {kind='token', id='explosive-blue-1', colour='blue', at='15,2'},
    {kind='token', id='explosive-blue-2', colour='blue', at='9,10'},
    {kind='crate', at='12,2'},
    {kind='crate', at='9,5'},
    {kind='crate', at='5,9'},
    {kind='crate', at='6,11'},
  },
  tiles = {'02A', '04A', '05A', '06A', '07A', '10A', '11A', '12A', '13A', '14A', '14A', '16A', '17A'}, -- as the guide lists them
  -- Where the readable labels put some of them: 02A the ruins tile, 2,1 to 5,6; 11A the column 6,6 to 7,9; 07A the AT-ST's
  -- tile with its pool, 8,6 to 11,8; 14A, 12A and 17A the south strip, west to east; 16A the south-east pool tile,
  -- 12,6 to 15,9. The others are not legible on the scan.
  table = nil,
  alignment = 'Not lined up with the mod\'s 3D model of this map. Line it up from a live load: read where the loaded map\'s crates, explosive tokens and deployment points sit on the table.',
}

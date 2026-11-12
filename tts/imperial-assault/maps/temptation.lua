-- Temptation, a red side mission of the Core Set campaign (Diala Passil): its playable grid in Buddy's map format
-- (maps/FORMAT.md). Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (page 7),
-- by laying a square grid over the scan: in the map crop (page pixels 95 to 1510 across, 350 to 1550 down) one square
-- is about 106.5 pixels, the first column and row starting at 15, and every tile edge falls on a grid line. The board
-- fills 13 columns by 11 rows. Only coordinates and our own labels are here.
--
-- Walls: the indoor tiles (the Holocron Chamber 28B, the corridor 27B) are closed wherever no jigsaw connector joins
-- them to a neighbour, as Aftermath's indoor tiles are; the corridor's long east side against the courtyard is therefore a
-- wall, and the chamber opens only through its door and into the small nook (36B) below it. Seams between outdoor tiles
-- are taken as open. The ruins tile (02A, the courtyard at 6,4 to 9,9) is the same tile as Brushfire's ruins, in the
-- same orientation: the same blocking rocks and dotted red lines.
-- UNSURE: the courtyard's north edge (6,3 to 9,3 S) and the west half of its south edge (6,9 and 7,9 S) meet their
-- neighbours with no jigsaw connector, so on the physical tiles they may be flat, walled edges. They are left open here;
-- check them against the physical tiles or a live load.
--
-- North is the top of the guide's map. The mod's own model of this map has not been lined up with the grid.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end

IAMap.define{
  id = 'temptation', name = 'Temptation', mission = 'temptation',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; tile seams checked by edge darkness and for jigsaw connectors',
  source = 'Core Campaign Guide, page 7, read 12 November 2026',
  rows = {
    '#########..##',   -- 1: a small forest piece; crate 11,1
    '###........##',   -- 2: the north room (32B) at 4,2 to 5,3; forest from 6,2
    '###.......d##',   -- 3: crate 4,3; a stormtrooper at 10,3; the stream at 11,3
    '###......dd##',   -- 4: the corridor (27B) 4,4 to 5,9; the courtyard (02A) 6,4 to 9,9, crate 6,4 on its stones; the stream 10,4 and 11,4
    '###.....b..##',   -- 5: a Royal Guard at 4,5; a rock (blocking) at 9,5; a stormtrooper at 10,5
    '...........##',   -- 6: the Holocron Chamber (28B) 1,6 to 3,8, red point 1,6; the door on 3,6 and 3,7 E
    '......b....##',   -- 7: a rock (blocking) at 7,7
    '............#',   -- 8: the second Royal Guard at 4,8; the south-east field from 10,8
    '..#..........',   -- 9: the nook (36B) at 1,9 and 2,9; the courtyard's stones at 6,9 and 7,9
    '###..........',   -- 10: the south room (32B) 4,10 to 5,11; the Nexu at 5,10; the entrance at 12,10
    '###......####',   -- 11: crate 9,11
  },
  walls = {
    '3,8 E',                                         -- the chamber against the corridor, below the door
    '5,4 E', '5,5 E', '5,6 E', '5,7 E', '5,8 E', '5,9 E',  -- the corridor's long east side against the courtyard
  },
  impassable = {
    '6,4 S', '7,4 S',    -- dotted red line below the ruined stones on the courtyard's north row
    '6,9 N', '7,9 N',    -- and above the stones on its south row
  },
  doors = {{id='chamber-door', at={'3,6 E', '3,7 E'}}},  -- two squares wide, between the chamber and the corridor
  points = {
    {kind='entrance', at='12,10'},
    {kind='deployment', id='red', colour='red', at='1,6'},
    {kind='crate', at='11,1'},
    {kind='crate', at='4,3'},
    {kind='crate', at='6,4'},
    {kind='crate', at='9,11'},
  },
  areas = {
    ['holocron-chamber'] = block(1, 6, 3, 8),   -- tile 28B, as the guide names it
  },
  tiles = {'02A', '09A', '10A', '13A', '14A', '18A', '18A', '27B', '28B', '32B', '32B', '36B', '38B', '38B'}, -- as the guide lists them
  -- Where the readable labels put some of them: 28B the chamber, 36B the nook below it, 32B the rooms at 4,2 and 4,10,
  -- 27B the corridor, 38B the forest at 6,2 to 7,3 and at 6,10 to 7,11, 02A the courtyard, 14A the forest at 8,10 to 9,11,
  -- 18A the forest at 10,6 to 11,7 and (probably) the piece at 10,1 to 11,1. The others are not legible on the scan.
  table = nil,
  alignment = 'Not lined up with the mod\'s 3D model of this map. Line it up from a live load: read where the loaded map\'s door, crates and red deployment point sit on the table.',
}

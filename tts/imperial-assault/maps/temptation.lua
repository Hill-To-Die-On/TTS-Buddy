-- Temptation, a red side mission of the Core Set campaign (Diala Passil): its playable grid in Buddy's map format
-- (maps/FORMAT.md). Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (page 7),
-- by laying a square grid over the scan: in the map crop (page pixels 95 to 1510 across, 350 to 1550 down) one square
-- is about 106.5 pixels, the first column and row starting at 15, and every tile edge falls on a grid line. The board
-- fills 13 columns by 11 rows. Only coordinates and our own labels are here.
--
-- Walls: the indoor tiles (the Holocron Chamber 28B, the corridor 27B) are closed wherever no jigsaw connector joins
-- them to a neighbour, as Aftermath's indoor tiles are; the corridor's long east side against the courtyard is therefore a
-- wall, and the chamber opens only through its door and into the small nook (36B) below it. The ruins tile (02A, the
-- courtyard at 6,4 to 9,9) is the same tile as Brushfire's ruins, in the same orientation: the same blocking rocks and
-- dotted red lines. Outdoor seams follow the same rule as indoor ones: the Rules Reference makes walls the solid black
-- lines along tile boundaries, so a straight seam (both tiles' black rims, no jigsaw connector) is a wall and a jigsaw
-- seam is open.
--
-- Cross-checked on 12 November 2026: the file drawn over the scan, and the darkness across every internal edge measured.
-- That settled the first reading's doubt: the courtyard's north edge (6,3 to 9,3 S), the west half of its south edge
-- (6,9 and 7,9 S) and the seams east of it (9,4, 9,5 and 9,8 to 9,10 E) are straight seams, so walls. Everything else
-- agreed.
--
-- North is the top of the guide's map. The mod's own model of it fits this grid offline (see alignment).
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end

IAMap.define{
  id = 'temptation', name = 'Temptation', mission = 'temptation',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; cross-checked with an overlay on the scan and a darkness measure of every internal edge',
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
    '6,3 S', '7,3 S', '8,3 S', '9,3 S',             -- the courtyard's north edge against the north forest (straight seam)
    '6,9 S', '7,9 S',                               -- the west half of its south edge
    '9,4 E', '9,5 E',                               -- its east side against the stream tile, north of the jigsaw tab
    '9,8 E', '9,9 E', '9,10 E',                     -- and south of it, down to the south strip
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
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -1.53, z -1.30, square 5.150, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's door, crates and red deployment point sit.",
}

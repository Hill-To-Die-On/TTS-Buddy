-- Drawn In, a Core Set campaign story mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 34), by
-- laying a square grid over the scan: square 1,1's top-left at page pixel 237.5,698, one square 140.3 pixels, and the
-- board fills 13 columns by 14 rows. Walls are the black lines along tile boundaries, checked by eye on zoomed crops
-- and by measuring how dark each grid edge is: walls about 60 to 70 on a 0 to 255 scale, open seams and the dark floor
-- about 85 to 130 (this map's floor is darker than Aftermath's, so the eye decided wherever the numbers were close,
-- and edges under a figure token were judged by eye only). Only coordinates and our own labels are here.
--
-- Unsure: the impassable edge at 6,13 E (a red dashed line along a rail in tile 25A, clear for the upper half of the
-- square and fading below; it may run on into 6,14). The E-Web's printed token covers 6,13 and 6,14; the engine treats
-- it as one square, so the mission starts it at 6,13. The guide names no areas on this map.
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment.
IAMap.define{
  id = 'drawn-in', name = 'Drawn In', mission = 'drawn-in',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; walls also measured by edge darkness',
  source = 'Core Campaign Guide, page 34, read 12 November 2026',
  rows = {
    '###..........',   -- 1: the hall (19A) at 4 to 9, the medical room (20A) at 10 to 13
    '###..........',   -- 2
    '............b',   -- 3: the small room (28A) at 1 to 3; a pod (blocking) at 13,3
    '......xx.....',   -- 4: the shaft in the hall (impassable, dashed red) at 7 to 8, rows 4 and 5
    '......xx....b',   -- 5: a pod (blocking) at 13,5
    '.............',   -- 6: the hologram room's top band (24A) at 1 to 3
    '....#..#....#',   -- 7: the hub's north arm (26A) at 6 and 7; the brown room (21A) at 9 to 12
    '......b.....#',   -- 8: the hub at 5 to 8, a console (blocking) at 7,8
    '#...........#',   -- 9
    '#..##..#....#',   -- 10: a small tile (36A) at 2 and 3; the hub's south arm at 6 and 7
    '....#..#....#',   -- 11: the south-west room (23A) at 1 to 4; the bottom room (25A) starts at 6 and 7
    '.b..........#',   -- 12: crates (blocking) at 2,12; two small rooms (31A, 32A) at 9 to 12
    '............#',   -- 13
    '..........###',   -- 14: a small tile (36A) at 9 and 10
  },
  walls = {
    '3,5 E', '3,6 E',                    -- the small room and the hologram room's band against the hall
    '3,5 S',                             -- the small room against the band (open at columns 1 and 2)
    '4,6 S',                             -- the hall against the hologram room
    '9,6 S',                             -- the hall against the brown room
    '12,6 S',                            -- the medical room against the brown room (open at 10 and 11)
    '9,1 E', '9,2 E', '9,5 E', '9,6 E',  -- the hall against the medical room, either side of the door
    '2,9 S', '3,9 S',                    -- the hologram room against the small tile below it
    '4,14 E',                            -- the south-west room against the bottom room (open at rows 12 and 13)
    '8,14 E',                            -- the bottom room against the small tile at 9,14
    '9,11 S', '10,11 S',                 -- the brown room against the small room 31A (open into 32A)
  },
  impassable = {'6,13 E'},               -- a rail with a red dashed line in the bottom room
  doors = {
    {id='door-west', at={'3,3 E', '3,4 E'}},     -- the small room to the hall
    {id='door-east', at={'9,3 E', '9,4 E'}},     -- the hall to the medical room
    {id='door-hub-west', at={'4,8 E', '4,9 E'}}, -- the hologram room to the hub
    {id='door-hub-east', at={'8,8 E', '8,9 E'}}, -- the hub to the brown room
  },
  points = {
    {kind='entrance', at='6,4'},
    {kind='deployment', id='green-1', colour='green', at='12,1'},
    {kind='deployment', id='green-2', colour='green', at='12,10'},
    {kind='deployment', id='green-3', colour='green', at='3,10'},
    {kind='deployment', id='green-4', colour='green', at='9,14'},
    {kind='terminal', id='terminal-1', at='2,4'},   -- the power stations
    {kind='terminal', id='terminal-2', at='12,7'},
    {kind='terminal', id='terminal-3', at='8,12'},
    {kind='terminal', id='terminal-4', at='2,14'},
    {kind='crate', at='3,6'},
    {kind='crate', at='13,4'},
    {kind='crate', at='9,11'},
    {kind='crate', at='4,12'},
  },
  tiles = {'19A', '20A', '21A', '23A', '24A', '25A', '26A', '28A', '31A', '32A', '36A', '36A'}, -- as the guide lists them
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 1.75, z 1.02, square 4.500, turn 0, 8 of 8 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, terminals and crates sit.",
}

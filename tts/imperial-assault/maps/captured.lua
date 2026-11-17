-- Captured, the Core campaign's forced mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 5), by laying
-- a square grid over the scan: square 1,1's corner at page pixel 173.5,341.5, one square 80 pixels (the map is small on
-- this page), 16 columns by 15 rows. Only coordinates and our own labels are here.
--
-- How the edges were settled. Edge darkness on this small scan does not separate walls from seams well (open floor in
-- the Trash Compactor measures 70 to 80, like a wall), so each tile boundary was read by eye on zoomed crops and checked
-- against how the mission plays:
-- * The Trash Compactor (tile 19B) is closed on its east, north and south sides; only its west door and the two
--   one-row alcoves north and south of it (tiles at 9,4 to 10,4 and 9,11 to 10,11) open into it. That is why the red
--   tokens teleport figures into it and why its yellow tokens are the passageways out. Edge darkness agrees on the
--   south side (compactor against the brown room 72 and 73; corridor against brown room 90 and 83, open).
-- * The Hallway (8,2 to 11,3) is walled from the alcove at 9,4 to 10,4 (67 and 72 against about 90 elsewhere).
-- * The Storage Room is closed except its west door, which opens onto the small tile at 5,11 to 6,14. That tile joins
--   the bottom-left room (4,11 E and 4,12 E measured dark, 60 and 51, but the label's leader line and the rooms' rims
--   cross there; walled, the Storage Room and the green point at 5,13 could not be reached at all). So the west half is
--   reached only through the locked doors or the compactor.
-- Unsure (sure = medium): which squares of the compactor are difficult. Its blue lines split it into three grating and
-- debris patches (taken as difficult) and the sludge with the corner floor (taken as open); it could be the other way
-- round. The edge between the brown room and the small east room (15,12 to 15,13 E) is read as open.
--
-- North is the top of the guide's map. The mod's own 3D model fits this grid offline (see alignment).
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end

IAMap.define{
  id = 'captured', name = 'Captured', mission = 'captured',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 80 page pixels a square and read square by square; walls read by eye and checked against the mission\'s rules',
  source = 'Core Campaign Guide, page 5, read 12 November 2026',
  rows = {
    '###########....#',   -- 1: the officers' room (12,1 to 15,4)
    '##.............#',   -- 2: the north-west room (3,2), its corridor (6,2 to 7,3), the Hallway (8,2 to 11,3)
    '#............b.#',   -- 3: a console (blocking) at 14,3
    '#....###..#....#',   -- 4: the alcove above the compactor at 9,4 to 10,4
    '#...##..dddd..##',   -- 5: the compactor (7,5 to 12,10); the red corridor 13,5 to 14,10
    '...###....dd..##',   -- 6: the west room starts (1,6 to 3,9)
    '......d.........',   -- 7: the compactor's west door at 6/7; the cell (15,7 to 16,8) behind its door at 14/15
    '......d.........',   -- 8
    '...###...dd...##',   -- 9
    '#...##..ddd...##',   -- 10: the bottom-left room (2,10 to 4,12)
    '#.....##.......#',   -- 11: the small tile 5,11 to 6,14; the alcove 9,11 to 10,11; the brown room 11,11 to 15,14
    '#...............',   -- 12: the Storage Room (7,12 to 10,15); the small east room 16,12 to 16,13
    '####............',   -- 13
    '####...bb......#',   -- 14: crates (blocking) at 8,14 and 9,14
    '######....######',   -- 15
  },
  walls = {
    '9,3 S', '10,3 S',                                   -- the Hallway against the alcove above the compactor
    '12,4 S',                                            -- the officers' room against the compactor
    '12,5 E', '12,6 E', '12,7 E', '12,8 E', '12,9 E', '12,10 E', -- the compactor against the red corridor
    '11,10 S', '12,10 S',                                -- the compactor against the brown room
    '9,11 S', '10,11 S', '10,11 E',                      -- the south alcove against the Storage Room and the brown room
    '10,12 E', '10,13 E', '10,14 E',                     -- the Storage Room against the brown room
    '6,12 E',                                            -- the small west tile against the Storage Room, above its door
  },
  doors = {
    {id='hallway-door', at={'7,2 E', '7,3 E'}},          -- locked
    {id='compactor-door', at={'6,7 E', '6,8 E'}},
    {id='cell-door', at={'14,7 E', '14,8 E'}},
    {id='storage-door', at={'6,13 E', '6,14 E'}},        -- locked
  },
  points = {
    {kind='entrance', at='16,8'},                        -- the blue Rebel token in the cell
    {kind='deployment', id='green-nw', colour='green', at='5,2'},
    {kind='deployment', id='green-sw', colour='green', at='5,13'},
    {kind='deployment', id='green-se', colour='green', at='16,13'},
    {kind='terminal', id='terminal-yellow-1', colour='yellow', at='3,3'},
    {kind='terminal', id='terminal-yellow-2', colour='yellow', at='3,11'},
    {kind='terminal', id='terminal-red', colour='red', at='13,12'},
    {kind='token', id='equipment', colour='neutral', at='9,2'},
    {kind='token', id='red-hallway', colour='red', at='10,3'},
    {kind='token', id='red-storage', colour='red', at='10,12'},
    {kind='token', id='yellow-1', colour='yellow', at='12,7'},
    {kind='token', id='yellow-2', colour='yellow', at='12,8'},
  },
  areas = {
    hallway = block(8, 2, 11, 3),                        -- tile 30A
    ['trash-compactor'] = block(7, 5, 12, 10),           -- tile 19B
    ['storage-room'] = block(7, 12, 10, 15),             -- tile 22A
  },
  tiles = {'19B', '21A', '22A', '23A', '24A', '25A', '27A', '28A', '30A', '32A', '32A', '33A', '34A', '36A', '36B', '36B', '37B'},
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -3.07, z -0.14, square 4.300, turn 0, 3 of 3 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors and terminals sit.",
}

-- Chain of Command, a Core Set campaign story mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 36), by
-- laying a square grid over the scan: square 1,1's top-left at page pixel 387.4,651.9, one square 151.4 pixels, and
-- the board fills 13 columns by 14 rows. Walls are the black lines along tile boundaries, checked by eye on zoomed
-- crops and by measuring how dark each grid edge is: walls about 60 to 72 on a 0 to 255 scale, open seams about 80 to
-- 130. Only coordinates and our own labels are here.
--
-- The Hangar (19A) opens on its middle two squares on three sides, as it does on Drawn In's map: to the brown room
-- (21A) at rows 6 and 7, to the red-grated corridor (27A) at rows 6 and 7, and to the room below (23A) at columns 7
-- and 8. The south opening's puzzle seam straddles columns 7 and 8 with a short dark corner at 7's west end; read as
-- open on both.
--
-- The four red deployment points (the inactive AT-ST's footprint) sit on the Hangar's shaft, which has a dashed red
-- (impassable) border. The map format refuses points on impassable squares, so they are kept here as redPoints, a
-- list the checker does not read, and the mission deploys to the Hangar area with those squares. The corridor's red
-- grating has no outline: plain floor.
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end

IAMap.define{
  id = 'chain-of-command', name = 'Chain of Command', mission = 'chain-of-command',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; walls also measured by edge darkness',
  source = 'Core Campaign Guide, page 36, read 12 November 2026',
  rows = {
    '....#########',   -- 1: the Operations Room (28A) at 1 to 3, a small tile (36A) at 4
    '....#########',   -- 2
    '...#######..#',   -- 3: a small tile (36A) at 11 and 12 above the corridor
    '............#',   -- 4: the brown room (21A) at 1 to 4, the Hangar (19A) at 5 to 10, the corridor (27A) at 11 and 12
    '............#',   -- 5
    '............#',   -- 6
    '.......xx...#',   -- 7: the Hangar's shaft (impassable) at 8 and 9, rows 7 and 8: the red points
    '.......xx...#',   -- 8
    '#...........#',   -- 9: the hologram room (24A) starts at 2 to 4
    '#............',   -- 10: the bottom room (23A) at 6 to 9, the entrance room (22A) at 10 to 13
    '#.........b..',   -- 11: a console block (blocking) at 11,11 and 11,12
    '##....b...b..',   -- 12: crates (blocking) at 7,12
    '#####........',   -- 13
    '##########..#',   -- 14: a small tile (36A) at 11 and 12
  },
  walls = {
    '3,3 S',                                -- the Operations Room against the brown room, beside the door
    '4,4 E', '4,5 E', '4,8 E',              -- the brown room against the Hangar (open at rows 6 and 7)
    '4,8 S',                                -- the brown room against the hologram room (open at 2 and 3)
    '4,9 E', '5,9 S',                       -- the hologram room against the Hangar
    '5,10 E',                               -- the hologram room against the bottom room (open at rows 11 and 12)
    '6,9 S', '9,9 S',                       -- the Hangar against the bottom room (open at 7 and 8)
    '10,9 S',                               -- the Hangar against the entrance room
    '10,4 E', '10,5 E', '10,8 E', '10,9 E', -- the Hangar against the corridor (open at rows 6 and 7)
    '9,10 E', '9,11 E', '9,12 E', '9,13 E', -- the bottom room against the entrance room
  },
  doors = {
    {id='operations-door', at={'1,3 S', '2,3 S'}}, -- the Operations Room to the brown room
  },
  points = {
    {kind='entrance', at='12,11'},
    {kind='deployment', id='green-1', colour='green', at='1,7'},
    {kind='deployment', id='green-2', colour='green', at='6,13'},
    {kind='deployment', id='green-3', colour='green', at='13,10'},
    {kind='terminal', id='terminal-1', at='10,4'},
    {kind='terminal', id='terminal-2', at='3,11'},
    {kind='terminal', id='terminal-3', at='11,14'},
    {kind='crate', at='3,1'},
    {kind='crate', at='5,4'},
    {kind='crate', at='1,8'},
    {kind='crate', at='9,12'},
  },
  redPoints = {'8,7', '9,7', '8,8', '9,8'}, -- red deployment points on the shaft (see the header)
  areas = {
    ['operations-room'] = block(1, 1, 3, 3), -- tile 28A, as the guide labels it
    hangar = block(5, 4, 10, 9),             -- tile 19A, as the guide labels it (the shaft included)
  },
  tiles = {'19A', '21A', '22A', '23A', '24A', '27A', '28A', '36A', '36A', '36A'}, -- as the guide lists them
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -4.72, z 1.06, square 4.440, turn 0, 7 of 7 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's door, terminals and crates sit.",
}

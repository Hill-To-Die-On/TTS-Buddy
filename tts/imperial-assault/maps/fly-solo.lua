-- Fly Solo, a Core Set campaign story mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 30), by
-- laying a square grid over the scan: square 1,1's top-left corner sits at about 204,777 on the page and one square is
-- about 147 pixels; the board fills 11 columns by 16 rows. Walls are where the tiles' dark borders meet flat (no puzzle
-- tab); openings are the two squares either side of a tab. Edge darkness measured walls at about 55 to 65 on a 0 to 255
-- scale; tokens lying over an edge darken it too, so every join was also checked by eye on zoomed crops. Only
-- coordinates and our own labels are here.
--
-- Unsure: the ledge at 8,3 to 9,3 has dashed red (impassable) borders on its south and east sides, and is read as
-- open to the stairs at 7,3 and to the street to its north. The dashed red line under 9,5 is read as an impassable
-- edge. The tavern's furniture, the cantina's bar and its round window carry no red border, so they are open floor.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end

IAMap.define{
  id = 'fly-solo', name = 'Fly Solo', mission = 'fly-solo',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; tile joins checked by eye and by edge darkness',
  source = 'Core Campaign Guide, page 30, read 12 November 2026',
  rows = {
    '#..........',   -- 1: the street across the north (2 to 11); green points at 2,1 and 11,1
    '#..........',   -- 2
    '...........',   -- 3: the tavern (1 to 4), the alley (5 to 6), the stair building (7 to 10), a yard at 11,3 to 11,4
    '...........',   -- 4
    '.......b..#',   -- 5: a blocking hatch at 8,5
    '.........##',   -- 6
    '#..#..#..##',   -- 7: passages at 2,7 to 3,8 and 8,7 to 9,7; the entrance at 5,7
    '#..###...##',   -- 8: the trooper room starts at 7,8
    '....#....##',   -- 9: the cantina (1 to 4); the trooper room (6 to 9)
    '.........##',   -- 10: the vestibule at 5,10 to 5,11
    '........###',   -- 11
    '....#######',   -- 12
    '........###',   -- 13: the Back Room (5 to 8, rows 13 to 16)
    '.........##',   -- 14: the two small south-west rooms (1 to 4); the Storage Closet at 9,14 to 9,15
    '.........##',   -- 15
    '####....###',   -- 16
  },
  walls = {
    '4,2 S',                               -- the tavern's north wall east of its opening
    '7,2 S', '10,2 S', '11,2 S',           -- the stair building's and the yard's north walls
    '4,3 E', '4,4 E', '4,5 E', '4,6 E',    -- the tavern against the alley
    '6,3 E', '6,4 E', '6,5 E', '6,6 E',    -- the alley against the stair building
    '3,13 S', '4,13 S',                    -- the cantina against the south-west room with the doors
    '4,13 E',                              -- the cantina against the Back Room
  },
  impassable = {'8,3 S', '9,3 S', '9,3 E', '9,5 S'},   -- dashed red edges round the ledge and under 9,5
  blocked = {'6,14 S', '7,14 S', '6,14 E'},            -- the Back Room's counter (solid red lines)
  doors = {
    {id='back-room-door', at={'4,14 E', '4,15 E'}},   -- the door to the Back Room, locked
    {id='bar-door', at={'5,10 E', '5,11 E'}},         -- the vestibule to the trooper room
  },
  points = {
    {kind='entrance', at='5,7'},
    {kind='deployment', id='green-1', colour='green', at='2,1'},
    {kind='deployment', id='green-2', colour='green', at='11,1'},
    {kind='deployment', id='blue', colour='blue', at='2,14'},
    {kind='crate', at='6,4'},
    {kind='crate', at='4,9'},
    {kind='crate', at='8,11'},
    {kind='crate', at='9,15'},
  },
  areas = {
    ['back-room'] = block(5, 13, 8, 16),        -- tile 22B
    ['storage-closet'] = {'9,14', '9,15'},      -- tile 36B
  },
  tiles = {'04B', '06B', '11B', '12B', '13B', '14B', '16B', '17B', '18B', '18B', '21B', '22B', '24B', '32B', '34B', '35B', '36B', '39B', '39B'}, -- as the guide lists them
  -- Where the guide's labels put some of them: 14B, 11B, 13B and 16B the street, 04B the tavern, 12B the alley, 06B
  -- the stair building, 18B the yard and the entrance square, 17B and 39B the west passage, 39B the east passage, 24B
  -- the trooper room, 35B the vestibule, 32B and 34B the south-west rooms, 22B the Back Room, 36B the Storage Closet.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -1.89, z -2.52, square 3.667, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors and crates sit.",
}

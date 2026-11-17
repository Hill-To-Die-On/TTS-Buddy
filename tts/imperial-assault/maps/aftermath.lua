-- Aftermath, the Core Set campaign's introductory mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 4), by
-- laying a square grid over the scan: one square is about 132 pixels there, and the board fills 12 columns by 8 rows.
-- Walls are the black lines along tile boundaries, checked by measuring how dark each grid edge is (walls about 60 to
-- 69 on a 0 to 255 scale; seams and open floor lighter) and by eye. Only coordinates and our own labels are here.
--
-- North is the top of the guide's map. The mod's own 3D Aftermath model fits this grid offline (read from the cached
-- save, not yet checked live): see alignment below.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end
local atrium = block(8, 6, 11, 8)
table.insert(atrium, 1, '10,5'); table.insert(atrium, 1, '9,5')

IAMap.define{
  id = 'aftermath', name = 'Aftermath',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; walls also measured by edge darkness',
  source = 'Core Campaign Guide, page 4, read 12 November 2026',
  rows = {
    '....########',   -- 1: the jungle's north edge; the Rebel entrance at 3,1
    '........####',   -- 2: the Storage Room starts at column 5
    '..........##',   -- 3: the red point's nook at 4,3; the small room 9,3 to 10,4
    '..........##',   -- 4
    '..........##',   -- 5: the Atrium's north arm at 9,5 and 10,5
    'dd..........',   -- 6: a pool (difficult) at 1,6 and 2,6; the corridor at 7,6; the Atrium; a nook at 12,6
    '#d..........',   -- 7: the pool reaches 2,7
    '#######....#',   -- 8: the Atrium's south row
  },
  walls = {
    '4,2 E',                                -- jungle against the Storage Room
    '4,2 S', '3,3 E', '3,4 E', '4,4 S',     -- round the red point's nook, which opens only into the Storage Room
    '3,3 S',                                -- a wall in the jungle where two tiles meet
    '4,5 E',                                -- jungle against the Storage Room
    '5,5 S', '6,5 S', '7,5 S', '8,5 S',     -- the Storage Room's south side
    '8,5 E',                                -- the Storage Room against the Atrium's north arm
  },
  blocked = {'6,3 S', '7,3 S', '6,4 E'},     -- the shelf in the Storage Room (solid red line on those edges)
  doors = {{id='atrium-door', at={'6,6 E', '6,7 E'}}}, -- two squares wide, between the jungle and the corridor
  points = {
    {kind='entrance', at='3,1'},
    {kind='deployment', id='green', colour='green', at='2,7'},
    {kind='deployment', id='yellow-1', colour='yellow', at='1,1'},
    {kind='deployment', id='yellow-2', colour='yellow', at='12,7'},
    {kind='deployment', id='red', colour='red', at='4,3'},
    {kind='terminal', id='terminal-1', at='7,2'},
    {kind='terminal', id='terminal-2', at='6,4'},
    {kind='terminal', id='terminal-3', at='3,7'},
    {kind='terminal', id='terminal-4', at='10,8'},
    {kind='crate', at='5,2'},
    {kind='crate', at='4,7'},
    {kind='crate', at='11,8'},
  },
  areas = {
    ['storage-room'] = block(5, 2, 8, 5),  -- tile 22B
    atrium = atrium,                       -- tile 25B
  },
  tiles = {'07A', '10A', '18A', '22B', '25B', '32B', '35B', '36B', '36B', '38B'}, -- as the guide lists them
  -- Where the guide's labels put some of them: 18A north-west jungle (label at 4,1), 10A west jungle (1,3), 22B the
  -- Storage Room, 36B the nooks at 4,3 to 4,4 and 12,6 to 12,7, 32B the room at 9,3 to 10,4, 38B the jungle at 4,6 to
  -- 6,7 (label at 5,6), 35B the corridor at 7,6 to 7,7, 25B the Atrium. 07A is not labelled; it is the south-west jungle.
  table = nil,
  alignment = 'The mod\'s own 3D Aftermath model (the one in the Core 3D maps bag, not the same-GUID Siege on Geonosis in the Lothal bag) fits this grid offline, to be confirmed live: its four terminals, three crates and Rebel entrance token land on the squares above of the same kind, its door on the edge between columns 6 and 7 at rows 6 and 7, and its named Core tiles where the guide\'s labels put them. Under the mapping in maps/aftermath-placement.lua, guide square (c, r) is at table x = 6c - 40.5, z = 26.5 - 6r (the layout origin is x -1.5, z -0.5, one square 6.0, no turn). No table field is set until one live reading of the loaded map\'s terminals confirms it.',
}

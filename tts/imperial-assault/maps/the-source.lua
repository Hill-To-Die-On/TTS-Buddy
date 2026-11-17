-- The Source, a Core Set campaign story mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 38), by
-- laying a square grid over the scan: square 1,1's top-left at page pixel 302,698.8, one square 127.3 pixels, and the
-- board fills 16 columns by 14 rows. Walls are the black lines along tile boundaries, checked by eye on zoomed crops
-- and by measuring how dark each grid edge is. This map's floors are grimy and dark, so edge darkness was only a hint
-- (walls 59 to 72, but some floor edges as low as 70); the eye decided. Only coordinates and our own labels are here.
--
-- Terrain: the red outlines are single-square blocking spaces (2,4 in the Incinerator, 14,1 and 13,2 in the
-- Inspection Station) and a two-square block at 7,7 and 7,8. The blue outlines in tile 19B enclose three grated
-- patches, read as difficult terrain; the orange-brown trim round 19B's edges is tile art, not an outline.
-- Unsure: whether the blue lines mean the grates (as read) or the water between them; whether the pipe along the
-- Inspection Station's conveyor (rows 1 and 2) is a wall (read as open: no black line on the square edge); the Nexu
-- bases (their printed tokens are larger than their bases).
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end
local junkShop = {'11,11', '12,11', '13,11'}
for _,at in ipairs(block(10, 12, 13, 13)) do junkShop[#junkShop+1] = at end
for _,at in ipairs({'10,14', '11,14', '12,14'}) do junkShop[#junkShop+1] = at end

IAMap.define{
  id = 'the-source', name = 'The Source', mission = 'the-source',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; walls checked by eye with edge darkness as a hint',
  source = 'Core Campaign Guide, page 38, read 12 November 2026',
  rows = {
    '#########....b.#',   -- 1: the Inspection Station (20B) at 10 to 15; a block at 14,1
    '....#####...b..#',   -- 2: the Incinerator (23B) at 1 to 4; a block at 13,2
    '...............#',   -- 3: the corridor (35B, 30B) at 5 to 9 joins the Incinerator to the Inspection Station
    '.b.............#',   -- 4: a block at 2,4
    '....##..#.ddd..#',   -- 5: a small tile (36B) at 7 and 8; the grated room (19B) at 10 to 15, grates at 11 to 13
    '#..##.....dd...#',   -- 6: a corridor tile (37B) at 2 and 3; the middle room (22A) at 6 to 9
    '#..##.b.......d.',   -- 7: a block at 7,7 and 7,8; a grate at 15,7 and 15,8; a small tile (36B) at 16
    '#.....b.......d.',   -- 8: the Security Station (21A) at 2 to 5, rows 8 to 12
    '#........dd....#',   -- 9: grates at 10,9 and 11,9
    '#.......#dddd..#',   -- 10: tiles 35A and 31A at 6 to 8; grates at 10 to 13
    '#.......##...###',   -- 11: the Junk Shop (24B) starts at 11 to 13
    '#.......#....###',   -- 12: the terminal room (28A) at 6 to 8, rows 12 to 14
    '.............###',   -- 13: a small tile (36B) at 1 with the red point; the bottom corridor (29A) at 2 to 5; a small tile (36A) at 9
    '............####',   -- 14
  },
  walls = {
    '7,4 S', '8,4 S',                       -- the corridor against the small tile below it (which opens into the middle room)
    '10,4 S', '11,4 S', '14,4 S', '15,4 S', -- the Inspection Station against the grated room, either side of the door
    '9,6 E', '9,7 E', '9,8 E', '9,9 E',     -- the middle room against the grated room
    '5,8 E', '5,9 E', '5,12 E',             -- the Security Station against the middle room and the terminal room (open at rows 10 and 11)
    '2,12 S', '5,12 S',                     -- the Security Station against the bottom corridor (open at 3 and 4)
    '6,9 S',                                -- the middle room against tile 35A (open at 7 and 8)
    '6,11 S',                               -- tile 35A against the terminal room (open at 7 and 8)
    '8,13 E', '8,14 E',                     -- the terminal room against the Junk Shop's side tile
    '11,10 S',                              -- the grated room against the Junk Shop, beside the door
  },
  doors = {
    {id='security-door', at={'2,5 S', '3,5 S'}},    -- the Incinerator to the corridor down to the Security Station
    {id='inspection-door', at={'12,4 S', '13,4 S'}}, -- the Inspection Station to the grated room
    {id='junk-door', at={'12,10 S', '13,10 S'}},     -- the grated room to the Junk Shop
  },
  points = {
    {kind='entrance', at='12,12'},
    {kind='deployment', id='green', colour='green', at='13,5'},
    {kind='deployment', id='yellow', colour='yellow', at='3,5'},
    {kind='deployment', id='red', colour='red', at='1,13'},
    {kind='terminal', id='terminal-1', at='7,13'},
    {kind='crate', at='6,3'},
    {kind='crate', at='6,7'},
    {kind='crate', at='10,7'},
    {kind='crate', at='9,14'},
  },
  areas = {
    incinerator = block(1, 2, 4, 5),            -- tile 23B, as the guide labels it
    ['inspection-station'] = block(10, 1, 15, 4), -- tile 20B
    ['security-station'] = block(2, 8, 5, 12),  -- tile 21A
    ['junk-shop'] = junkShop,                   -- tile 24B
  },
  tiles = {'19B', '20B', '21A', '22A', '23B', '24B', '28A', '29A', '30B', '31A', '35A', '35B', '36A', '36A', '36B', '36B', '37B'}, -- as the guide lists them
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 1.96, z 0.53, square 4.393, turn 0, 5 of 5 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, terminal and crates sit.",
}

-- Loose Cannon, a red side mission of the Core Set campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (page 10), by laying a
-- square grid over the scan as the Aftermath reader did: one square is about 111.4 pixels there, and the board fills 12
-- columns by 10 rows, plus a one-square stub that sticks out west of the Hangar and holds the entrance. Walls are the
-- black lines along tile boundaries, checked by measuring how dark each grid edge is (walls about 60 to 78 on a 0 to 255
-- scale on the sand, open seams and jigsaw joins lighter) and by eye; the Hangar's dark floor makes that measure weak
-- inside it, so its edges were read by eye. Only coordinates and our own labels are here. Working crops are in the
-- library: TTS Buddy\mission-reads\crops\loose-cannon-*.png.
--
-- Column 1 is the entrance stub; the guide's grid columns are shifted one to the east (guide column c is x = c+1).
-- North is the top of the guide's map.
--
-- Cross-checked on 12 November 2026: the file drawn over the scan (grid corner at page pixel 223,512), and the darkness
-- across every internal edge measured. It found one more straight seam (9,2 S). The entrance token is printed beside the
-- stub, with paper under it, so the stub stays one square with the entrance on it; everything else agreed.
--
-- The wall that blocks nothing: the Hangar's east wall, facing the Testing Grounds (the edges 7,3 E to 7,8 E), is
-- printed on the map, but the mission says it blocks neither movement nor line of sight. The format has no way to
-- mark a wall that is there but ignored, so the grid leaves those six edges open, and the mission repeats the rule as
-- text (rule wall-ignored). If a later mission on these tiles needs the wall, add '7,3 E' to '7,8 E' to walls.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end

IAMap.define{
  id = 'loose-cannon', name = 'Loose Cannon', mission = 'loose-cannon',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; walls also measured by edge darkness on the sand. The Hangar wall facing the Testing Grounds is left out on purpose (the mission ignores it). Less sure: the trench lip\'s exact ends, and where the Hangar opens to the rooms north and south (read as two squares each, columns 4 and 5).',
  source = 'Core Campaign Guide, page 10, read 12 November 2026',
  rows = {
    '#............',   -- 1: the north room (2 to 7; green point at 2,1, crate at 6,1) and the north sand (8 to 13)
    '#............',   -- 2
    '#............',   -- 3: the Hangar (2 to 7, rows 3 to 8), the Testing Grounds (8 to 11), the east strip (12, 13)
    '#............',   -- 4
    '#............',   -- 5
    '..xx.........',   -- 6: the entrance stub at 1,6; the Hangar pit (impassable, dashed red) at 3,6 to 4,7
    '#.xx.....bb..',   -- 7: the crate stack (blocking, solid red) at 10,7 and 11,7
    '#............',   -- 8
    '###..........',   -- 9: the south room (4, 5; green point at 5,10), a corridor (6), the south sand (7 to 13)
    '###..........',   -- 10
  },
  walls = {
    '2,2 S', '3,2 S', '6,2 S', '7,2 S',     -- the Hangar's north wall; it opens to the north room at 4 and 5
    '7,1 E', '7,2 E',                       -- the north room against the north sand
    '8,2 S', '9,2 S',                       -- the Testing Grounds' north-west corner against the north sand (straight seam
                                            -- to the jigsaw tab at 10,2)
    '11,3 E', '11,4 E', '11,7 E', '11,8 E', -- the Testing Grounds against the east strip; open on rows 5 and 6
    '6,8 S', '7,8 S',                       -- the Hangar's south wall; it opens to the south room at 4 and 5
    '8,8 S', '9,8 S', '10,8 S', '11,8 S',   -- the Testing Grounds' south side
    '6,9 E', '6,10 E',                      -- the south corridor against the south sand
  },
  -- The trench lip in the Testing Grounds: a dashed red line along single edges, an L round the trench's north-west.
  impassable = {'9,4 E', '9,5 N', '11,5 N', '9,5 W', '9,6 W', '9,7 W'},
  points = {
    {kind='entrance', at='1,6'},            -- the guide prints the token just north of the stub, off the board; the stub is its square
    {kind='deployment', id='green-nw', colour='green', at='2,1'},
    {kind='deployment', id='green-south', colour='green', at='5,10'},
    {kind='deployment', id='green-se', colour='green', at='13,9'},
    {kind='crate', at='6,1'},
    {kind='crate', at='5,9'},
    {kind='crate', at='11,8'},
    {kind='crate', at='12,10'},
  },
  areas = {
    hangar = block(2, 3, 7, 8),             -- tile 19A, pit included
    ['testing-grounds'] = block(8, 3, 11, 8), -- tile 02B
  },
  tiles = {'02B', '11B', '12B', '13B', '14B', '14B', '17B', '17B', '17B', '19A', '29A', '32A', '36A', '36A', '38A', '38A'}, -- as the guide lists them
  -- Where the guide's labels put some of them: 19A the Hangar, 02B the Testing Grounds, 32A the south room, 17B the
  -- north sand (label near 9,2) and the east strip (near 12,4 and 12,8), 13B the north sand (near 10,1), 14B the
  -- north-east and south-east corners, 12B the south sand (near 8,9), 11B the east strip (near 13,4). The one-square
  -- stub and the two one-by-two corridors (7,1 to 7,2 and 6,9 to 6,10) carry 36A or 38A labels, too small to read
  -- with certainty; 29A is the north room.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -5.42, z 0.00, square 5.030, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's crates and deployment points sit.",
}

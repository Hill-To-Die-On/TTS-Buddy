-- The Spice Job, a green side mission of the Core Set campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 14), by
-- laying a square grid over the scan as the Aftermath reader did: one square is about 109 pixels there (the grid's
-- north-west corner at pixel 240,493 of the page), and the board fills 13 columns by 11 rows. Every token sat squarely
-- in one square of that grid. Walls are the dark rims along tile edges; tiles join only where a jigsaw tab crosses
-- the seam. Terrain is the coloured outlines: blue round groups of squares (difficult), red round single squares
-- (blocking). Only coordinates and our own labels are here. The working crops are in the library,
-- TTS Buddy/mission-reads/crops/the-spice-job-*.png.
--
-- Cross-checked on 12 November 2026: the file drawn over the scan, and the darkness across every internal edge measured
-- (a straight seam reads like the board edge, a jigsaw seam or open floor lighter). It agreed square by square. The
-- cantina's blue outline, traced by colour, closes against its rim round exactly the grating squares marked difficult.
--
-- North is the top of the guide's map. The mod's own model of it fits this grid offline: see alignment.
local function block(x1, y1, x2, y2, skip)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do
    local at = x..','..y
    if not (skip and skip[at]) then out[#out+1] = at end
  end end
  return out
end

IAMap.define{
  id = 'the-spice-job', name = 'The Spice Job', mission = 'the-spice-job',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square at 1.5 to 2 times zoom; edge darkness measured but too noisy on these dark tiles to settle walls, so walls read by eye from the tile rims and jigsaw tabs',
  source = 'Core Campaign Guide, page 14, read 12 November 2026',
  rows = {
    '#########..##',   -- 1: the entrance end piece (36B): Chewbacca at 10,1, the Rebel entrance at 11,1
    '###dd........',   -- 2: the cantina (19B, columns 4 to 9) and the east hall (20B, columns 10 to 13); grating at 4,2 to 5,2
    '###dd..dd....',   -- 3: grating at 4,3 to 5,3 and 8,3 to 9,3 (the Nexu's corner)
    '...d...dd....',   -- 4: the west room (28B, columns 1 to 3) starts; grating at 4,4, 8,4 and 9,4
    '...d....d..b.',   -- 5: grating at 4,5 and 9,5; a barrel stack at 12,5 (blocking); the crate at 13,5
    '............b',   -- 6: a heap of sacks at 13,6 (blocking)
    '.....dd......',   -- 7: the Spice Room (24B) starts at 1,7; grating at 6,7 to 7,7 by the cantina's south opening
    '........#####',   -- 8: the south room (23B, columns 5 to 8) starts
    '......b.#####',   -- 9: the yellow point at 1,9; a wreck at 7,9 (blocking)
    '#.......#####',   -- 10: the Spice Room's south row starts at 2,10
    '####....#####',   -- 11: the south room's last row
  },
  walls = {
    '3,6 E', '3,7 E',              -- the cantina's west rim below its tab (the tab opens 3,4 to 4,5)
    '3,6 S',                        -- the west room against the Spice Room, east of the door
    '4,7 S', '5,7 S', '8,7 S',      -- the cantina's south rim either side of its tab (open at 6,7 to 7,8)
    '4,8 E',                        -- the Spice Room against the south room, north of the door
    '9,2 E', '9,3 E', '9,6 E', '9,7 E', -- the cantina's east rim either side of its tab (open at 9,4 to 10,5)
  },
  doors = {
    {id='spice-north', at={'1,6 S', '2,6 S'}}, -- from the west room into the Spice Room, two squares wide
    {id='spice-east', at={'4,9 E', '4,10 E'}}, -- from the south room into the Spice Room, two squares wide
  },
  points = {
    {kind='entrance', at='11,1'},
    {kind='deployment', id='green-1', colour='green', at='4,2'},
    {kind='deployment', id='green-2', colour='green', at='12,2'},
    {kind='deployment', id='green-3', colour='green', at='8,11'},
    {kind='deployment', id='yellow', colour='yellow', at='1,9'},
    {kind='crate', at='5,2'},
    {kind='crate', at='13,5'},
    {kind='crate', at='3,9'},
    {kind='crate', at='7,11'},
    -- Imperial mission tokens, the spice barrels, by the colour of their rings (the colour has no rule of its own)
    {kind='token', id='spice-red-1', colour='red', at='2,4'},
    {kind='token', id='spice-red-2', colour='red', at='1,5'},
    {kind='token', id='spice-yellow-1', colour='yellow', at='3,7'},
    {kind='token', id='spice-yellow-2', colour='yellow', at='4,8'},
    {kind='token', id='spice-blue-1', colour='blue', at='2,10'},
    {kind='token', id='spice-blue-2', colour='blue', at='3,10'},
  },
  areas = {
    -- tile 24B, which the guide names the Spice Room: 1,7 to 3,7, 1,8 to 4,10, less 1,10 (off the board)
    ['spice-room'] = block(1, 7, 4, 10, {['4,7']=true, ['1,10']=true}),
  },
  tiles = {'19B', '20B', '23B', '24B', '28B', '36B'}, -- as the guide lists them
  -- Where the labels put them: 19B the cantina (label at 9,7), 20B the east hall (13,7), 23B the south room (8,8), 24B
  -- the Spice Room (4,10), 28B the west room (1,4), 36B the entrance end piece at 10,1 to 11,1 (not labelled).
  -- Least sure: whether the pipe along the west side of 12,2 to 12,7 is a wall (read as open floor); that 3,7 and 4,8
  -- belong to the Spice Room rather than to the rooms beside it; and the grating squares read as difficult terrain
  -- (the blue outlines are clear, but 4,2 and 5,2 sit under a deployment point and a crate).
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 1.33, z -0.97, square 4.650, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, crates and deployment points sit.",
}

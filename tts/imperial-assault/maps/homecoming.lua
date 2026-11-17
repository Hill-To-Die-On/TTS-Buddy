-- Homecoming, a green side mission of the Core Set campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 13), by
-- laying a square grid over the scan: one square is about 95.8 pixels there (the scan is 2585 pixels wide), the grid's
-- north-west corner is at about (187, 261), and the board fills 13 columns by 14 rows. Each square was read by eye on
-- zoomed crops; walls are the thick dark lines between tiles, tile seams are the thin light ones. Only coordinates and
-- our own labels are here.
--
-- The Garage (tile 01B, columns 4 to 9, rows 5 to 10) is the same tile as Sorry About the Mess's, turned a quarter. Its
-- 2 by 2 ship is the T-16 (blocking), with a machine in one corner (blocking) and a sandy ledge inside the east door,
-- edged on two sides by a dotted red line, with steps south of it. The dotted lines on this map are read as impassable
-- edges.
--
-- Cross-checked on 12 November 2026: the file drawn over the scan, and the darkness across every internal edge measured
-- (a straight seam reads like the board edge, a jigsaw seam or open floor lighter). It agreed square by square.
--
-- North is the top of the guide's map. The mod's own model of it fits this grid offline: see alignment.
local function block(x1, y1, x2, y2, skip)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do if not (skip and skip[x..','..y]) then out[#out+1] = x..','..y end end end
  return out
end

IAMap.define{
  id = 'homecoming', name = 'Homecoming', mission = 'homecoming',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at about 95.8 pixels a square and read square by square on zoomed crops',
  source = 'Core Campaign Guide, page 13, read 12 November 2026',
  rows = {
    '####........#',   -- 1: the house (04B, 5 to 8), a strip (9) and the north-east yard (10 to 12); steps at 12,1
    '#........b...',   -- 2: the west yard from 2; a green point at 2,2; a well (blocking) at 10,2; the terrace at 12,2; a nook at 13,2 (18B)
    '.............',   -- 3: the entrance at 13,3, beside the terrace
    '........#...#',   -- 4: a crate at 1,4; Luke starts at 10,4
    '.........#..#',   -- 5: the Garage's north row (4 to 9); a crate at 6,5
    '..#..bb......',   -- 6: the T-16 at 6,6 to 7,7; the east yard (10 to 13)
    '.....bb......',   -- 7: the west door at 3,7 E; the ledge at 9,7 to 9,8 inside the east door; a green point at 13,7
    '..........b..',   -- 8: the red point at 6,8; a pump (blocking) at 11,8
    '..#..........',   -- 9: steps at 9,9; a crate at 11,9
    '....b....####',   -- 10: a machine (blocking) at 5,10; the south door at 6,10 S to 7,10 S
    '.d.....b.####',   -- 11: scrap (difficult) at 2,11; stacked crates (blocking) at 8,11 to 8,12
    '.......b.####',   -- 12
    '###......####',   -- 13: the terminal at 4,13; a crate at 6,13
    '###......####',   -- 14
  },
  walls = {
    '4,4 E', '8,1 E',                                -- the house's west wall at row 4 and east wall at row 1
    '4,4 S', '5,4 S', '6,4 S', '7,4 S', '8,4 S',     -- the Garage's north wall
    '3,5 E', '3,10 E',                               -- the Garage's west wall beside the west door
    '9,6 E', '9,9 E',                                -- the Garage's east wall beside the east door
    '4,10 S', '5,10 S', '8,10 S', '9,10 S',          -- the Garage's south wall beside the south door
  },
  impassable = {
    '11,2 E', '11,3 E', '12,3 S',                    -- the dotted edge round the terrace by the entrance (steps at 12,1)
    '8,7 E', '8,8 E', '9,6 S',                       -- the dotted edge round the ledge inside the east door (steps at 9,9)
    '12,6 E',                                        -- a ditch edge in the east yard (sure: low)
    '11,9 E',                                        -- a ditch edge beside the crate in the east yard (sure: low)
    '5,12 S', '5,13 E', '6,13 S', '7,13 S', '8,13 S', -- rocky ridges in the south yard round the crate at 6,13
  },
  doors = {
    {id='west-door', at={'3,7 E', '3,8 E'}},
    {id='east-door', at={'9,7 E', '9,8 E'}},
    {id='south-door', at={'6,10 S', '7,10 S'}},
  },
  points = {
    {kind='entrance', at='13,3'},
    {kind='deployment', id='red', colour='red', at='6,8'},
    {kind='deployment', id='green-1', colour='green', at='2,2'},
    {kind='deployment', id='green-2', colour='green', at='13,7'},
    {kind='terminal', id='terminal-1', at='4,13'},
    {kind='crate', at='1,4'},
    {kind='crate', at='6,5'},
    {kind='crate', at='11,9'},
    {kind='crate', at='6,13'},
    {kind='objective', id='luke-start', at='10,4'}, -- where the map shows Luke Skywalker at the start
  },
  areas = {
    -- tile 01B less its blocking squares; the T-16 is its own area, so no square is in two areas
    garage = block(4, 5, 9, 10, {['6,6']=true, ['7,6']=true, ['6,7']=true, ['7,7']=true, ['5,10']=true}),
    t16 = block(6, 6, 7, 7),
  },
  tiles = {'01B', '02B', '04B', '05B', '06B', '07B', '10B', '11B', '17B', '17B', '18B'}, -- as the guide lists them
  -- Labels the scan shows: 04B the house; 18B the nook at 13,2; 17B the pieces at 3,7 to 3,8 and 11,5 to 12,5; 05B the
  -- east yard (label at 13,6); 07B the west yard (label at 1,5); 11B the south-west (label at 1,9); 01B the Garage. The
  -- others (02B, 06B, 10B) are the north-east yard and the south yard; their exact squares were not needed.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -0.95, z 1.00, square 4.100, turn 0, 5 of 5 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, terminal, crates and points sit.",
}
-- Unsure: the edge between the strip at column 9 and the north-east yard at rows 1 to 3 (a grey line, read as open);
-- the two ditch edges in the east yard (faint red lines, read as impassable); whether the dotted lines are impassable
-- edges rather than impassable squares (read as edges, since the doors and the entrance open onto them).

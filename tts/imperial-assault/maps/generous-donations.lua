-- Generous Donations, a Core campaign story mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 18). The
-- page scan was gridded by fitting the faint square lines on the interior floors and the board's outer edges: one
-- square is about 91.4 pixels there, with square edges at page x = 973 + 91.4k and y = 277 + 91.4k, and the board
-- fills 16 columns by 14 rows. Each square was then read by eye on the gridded scan, the seams between tiles on
-- closer crops, and the red outlines also by measuring how red each grid edge is. Only coordinates and our own labels
-- are here.
--
-- Cross-checked square by square on 12 November 2026 by a second reader, on fresh crops of the same scan with the same
-- grid (it lines up with the tile edges to within about 3 pixels) and a fresh measurement of how dark and how red every
-- grid edge is. Every square, wall, door, point and outline above was confirmed. One thing was missing and is added:
-- the dotted red lines on the stone stairs of the east forest tile (the 02A stairs, as on a-new-threat), along the
-- south side of 15,5 and 16,5 and the north side of 15,10 and 16,10; their west sides have no dotted line. The doubt
-- about the Command Room was settled: the guide's label names tile 23A, and the tile label in the south-west room's
-- corner reads 23A (the pool room's reads 24A, the middle room's 22A, the 1 by 2 strip at 6,7 to 6,8 is 39A), so the
-- area is that room only. The seam at 9,10 S is half hidden by the green point's token; it has no dark wall line and the
-- connector's outline runs down under the token, so it is open, as is 10,10 S.
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment below.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end
local poolRoom = block(2, 8, 5, 9)
for _,sq in ipairs({'3,7', '4,7', '5,7', '2,10', '3,10', '4,10'}) do poolRoom[#poolRoom+1] = sq end

IAMap.define{
  id = 'generous-donations', name = 'Generous Donations', mission = 'generous-donations',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 91.4 pixels a square and read square by square; cross-checked square by square on 12 November 2026 (four impassable stair edges added)',
  source = 'Core Campaign Guide, page 18, read 12 November 2026',
  rows = {
    '#######....#####',   -- 1: the north forest (8 to 11, rows 1 to 4)
    '######..bd....##',   -- 2: the entrance alcove (7, rows 2 and 3); a statue blocks 9,2; the pond (difficult) at 10,2, 9,3 and 10,3; the north-east forest (12 to 14, rows 2 to 4)
    '######..dd....##',   -- 3
    '#######.......##',   -- 4
    '######..........',   -- 5: the centre forest (7 to 12, rows 5 to 10) and the east forest (13 to 16)
    '######.bb.b.....',   -- 6: wreckage blocks 8,6, 9,6 and 11,6
    '##.......b....b.',   -- 7: the pool room (3 to 5); a forest strip at 6,7 and 6,8 outside its door; more wreckage at 10,7; a rock blocks 15,7
    '#...............',   -- 8
    '#....#......b...',   -- 9: a rock blocks 13,9
    '#...##..........',   -- 10: the pool room's south row (2 to 4)
    '..........######',   -- 11: the Command Room (1 to 4, rows 11 to 14); the middle room (5 to 8); a forest strip at 9,11 and 10,11
    '.b........######',   -- 12: a console blocks 2,12; the closet (9, 10, rows 12 and 13)
    '.....bb...######',   -- 13: a console blocks 6,13 and 7,13
    '........########',   -- 14
  },
  walls = {
    '8,4 S', '9,4 S', '10,4 S', '11,4 S', '12,4 S',  -- the north forests against the centre forest (straight tile edges)
    '11,4 E',                                         -- the north forest against the north-east forest, below their jigsaw seam
    '12,5 E', '12,6 E', '12,9 E', '12,10 E',          -- the centre forest against the east forest; 12,7 and 12,8 are a jigsaw seam
    '4,10 S',                                         -- the pool room against the Command Room; 2,10 and 3,10 open south (jigsaw seam)
    '4,11 E', '4,14 E',                               -- the Command Room against the middle room; 4,12 and 4,13 are a jigsaw seam
    '7,10 S', '8,10 S',                               -- the centre forest against the middle room
    '8,11 E',                                         -- the middle room against the forest strip; 8,12 and 8,13 open into the closet
  },
  impassable = {'15,5 S', '16,5 S', '15,9 S', '16,9 S'}, -- the dotted red edges of the stone stairs in the east forest
  doors = {
    {id='pool-door', at={'5,7 E', '5,8 E'}},      -- two squares wide, on the pool room's east side
    {id='closet-door', at={'9,11 S', '10,11 S'}}, -- two squares wide, on the closet's north side
  },
  points = {
    {kind='entrance', at='7,2'},
    {kind='deployment', id='green-west', colour='green', at='6,7'},
    {kind='deployment', id='green-south', colour='green', at='9,11'},
    {kind='deployment', id='yellow', colour='yellow', at='8,1'},
    {kind='deployment', id='red', colour='red', at='14,5'},
    {kind='terminal', id='terminal-pool', at='3,8'},
    {kind='terminal', id='terminal-west', at='2,13'},
    {kind='terminal', id='terminal-middle', at='5,11'},
    {kind='crate', at='4,7'},
    {kind='crate', at='10,6'},
    {kind='crate', at='16,10'},
    {kind='crate', at='2,14'},
  },
  areas = {
    -- The guide's Command Room label names tile 23A, the south-west room only (its corner label reads 23A; checked
    -- again on 12 November 2026). The pool room (24A), the middle room (22A) and the closet join it through open seams;
    -- they are listed as their own areas so a mission can add them.
    ['command-room'] = block(1, 11, 4, 14),
    ['pool-room'] = poolRoom,
    ['middle-room'] = block(5, 11, 8, 14),
    closet = block(9, 12, 10, 13),
  },
  tiles = {'01A', '02A', '04A', '10A', '18A', '22A', '23A', '24A', '32A', '39A', '39A'}, -- as the guide lists them
  -- Figures the guide map shows at the start: a Probe Droid at 12,4; an E-Web Engineer (two squares) at 7,10 and 8,10;
  -- Trandoshan Hunters at 15,8 and 14,10. Both E-Web squares are open floor here, so the mission's starting square 7,10
  -- (one square, as units.lua sizes the engineer) sits on the drawn token.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -2.15, z 1.00, square 4.150, turn 0, 7 of 7 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, terminals and crates sit.",
}

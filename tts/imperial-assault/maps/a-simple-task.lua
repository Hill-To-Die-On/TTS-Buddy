-- A Simple Task, a Core campaign story mission: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 17). The
-- page scan was gridded by finding the period and phase of its edge strength and then fitting the faint square lines
-- on the Command Room floor: one square is about 92.3 pixels there, with square edges at page x = 177 + 92.3k and
-- y = 232 + 92.3k, and the board fills 15 columns by 14 rows. Each square was then read by eye on the gridded scan,
-- and the seams between rooms, the alcoves and the red lines on closer crops. Only coordinates and our own labels
-- are here.
--
-- Cross-checked on 12 November 2026 by a second reader, square by square on grid overlays at 1x to 2.4x, with a
-- red-pixel mask for the red lines. Every square, wall, door and point was confirmed. One fix: the dotted red line
-- across the desert also runs down the west side of 12,12 and 12,10 (added '11,12 E' and '11,10 E' to impassable).
-- The 12,12 stretch is clear; the 12,10 stretch is half hidden under the Trandoshan Hunter's base, read from red dashes
-- at the same spacing as the rest of the line (sure: medium on that one edge). Row 11 has no line on that side.
-- The pool terminal: the map settles it as the Hangar door's (see the note on terminal-pool below).
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment below.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end

IAMap.define{
  id = 'a-simple-task', name = 'A Simple Task', mission = 'a-simple-task',
  trust = 'drafted', sure = 'medium',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 92.3 pixels a square and read square by square; cross-checked square by square on 12 November 2026 (two impassable edges added)',
  source = 'Core Campaign Guide, page 17, read 12 November 2026',
  rows = {
    '#......########',   -- 1: the Hangar (2 to 7)
    '#......########',   -- 2
    '........#######',   -- 3: the Hangar's west alcove at 1 and east alcove at 8 (rows 3 and 4)
    '....xx.......##',   -- 4: the pit (5 and 6, rows 4 and 5); the light room (9 and 10) and the north-east room (11 to 13)
    '#...xx.#.....##',   -- 5
    '#............##',   -- 6: the Hangar's south row; 8 to 10 lead from the light room down to the pool room
    '##........#..##',   -- 7: the Command Room (3 to 6, rows 7 to 10); the pool room (7 to 10); the north-east passage (12, 13)
    '##.b......#..##',   -- 8: a console blocks 4,8; the passage turns to sand
    '##.......##..##',   -- 9: the pool room's south row ends at 9
    '##...........b.',   -- 10: the desert starts at 7; wreckage blocks 14,10 and 14,11
    '#####........b.',   -- 11
    '#####..........',   -- 12
    '#####...#......',   -- 13
    '#####..########',   -- 14: the entrance alcove (6, 7)
  },
  walls = {
    '3,6 S', '6,6 S', '7,6 S',              -- the Hangar's south side, either side of the door
    '7,6 E',                                -- the Hangar against the square at 8,6
    '8,4 E',                                -- the east alcove against the light room
    '6,7 E', '6,10 E',                      -- the Command Room's east side; 6,8 and 6,9 open into the pool room (jigsaw seam)
    '6,10 S',                               -- the Command Room against the desert
    '7,9 S', '8,9 S', '9,9 S',              -- the pool room against the desert
    '10,6 E',                               -- the pool room side against the north-east room, below the door
    '9,12 E',                               -- two straight tile edges meet here, both with printed wall art
  },
  -- The dotted red line across the desert: down the west side of 12,10 (half under the Hunter's base, sure: medium),
  -- then along the south of 11,11, down the west side of 12,12 and along the south of 12,12 to 14,12.
  impassable = {'11,10 E', '11,11 S', '11,12 E', '12,12 S', '13,12 S', '14,12 S'},
  doors = {
    {id='hangar-door', at={'4,6 S', '5,6 S'}},       -- two squares wide, from the Hangar to the Command Room
    {id='north-east-door', at={'10,4 E', '10,5 E'}}, -- two squares wide, from the light room to the north-east room
  },
  points = {
    {kind='entrance', at='6,14'},
    {kind='deployment', id='green-north-east', colour='green', at='13,4'},
    {kind='deployment', id='green-east', colour='green', at='15,11'},
    {kind='deployment', id='green-west', colour='green', at='6,12'},
    {kind='deployment', id='red-west', colour='red', at='1,3'},
    {kind='deployment', id='red-east', colour='red', at='8,4'},
    {kind='terminal', id='terminal-hangar', at='3,4'},
    {kind='terminal', id='terminal-north-east', at='12,5'},
    -- terminal-pool counts 3 spaces (diagonals allowed) to the square beside either door, but its centre is nearer the
    -- Hangar door (about 3.8 squares to the door's middle against 4.3), and the map's walls leave only one working
    -- pairing: the pool room can be reached only through the north-east door, so that door is always open before a
    -- hero gets here, and the other terminal outside the Hangar (12,5) sits beside the north-east door. If this one
    -- opened the north-east door, nothing outside could open the Hangar door. So it opens the Hangar door.
    {kind='terminal', id='terminal-pool', at='8,8'},
    {kind='token', id='formula', colour='neutral', at='5,3'},
    {kind='crate', at='2,1'},
    {kind='crate', at='8,3'},
    {kind='crate', at='8,6'},
    {kind='crate', at='14,13'},
  },
  areas = {
    hangar = block(2, 1, 7, 6),            -- tile 19A, without its two alcoves
    ['command-room'] = block(3, 7, 6, 10), -- tile 23A
  },
  tiles = {'02B', '07B', '17B', '18B', '19A', '23A', '24A', '28A', '32A', '36A', '36A', '38A'}, -- as the guide lists them
  -- Figures the guide map shows at the start: stormtroopers at 11,6, 13,5 and 13,6; elite Trandoshan Hunters at 12,10
  -- and 12,12.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -4.17, z -2.01, square 4.250, turn 0, 7 of 7 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, terminals and crates sit.",
}

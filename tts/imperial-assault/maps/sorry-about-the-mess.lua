-- Sorry About the Mess, a green side mission of the Core Set campaign: its playable grid in Buddy's map format
-- (maps/FORMAT.md). Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide
-- page 12), by laying a square grid over the scan: one square is about 101 pixels there (the scan is 2570 pixels
-- wide), the grid's north-west corner is at about (252, 578), and the board fills 16 columns by 11 rows. Each square
-- was read by eye on zoomed crops; walls are the thick dark lines between tiles, tile seams are the thin light ones.
-- Only coordinates and our own labels are here.
--
-- The Garage (tile 01B) is the same tile as Homecoming's, turned a quarter: a 2 by 2 ship (blocking), a machine in one
-- corner (blocking), and a sandy ledge inside the door edged on two sides by a dotted red line, with steps beside it.
-- The dotted line is read as impassable edges, so a figure coming through the door climbs the steps to get in.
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
  id = 'sorry-about-the-mess', name = 'Sorry About the Mess', mission = 'sorry-about-the-mess',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at about 101 pixels a square and read square by square on zoomed crops',
  source = 'Core Campaign Guide, page 12, read 12 November 2026',
  rows = {
    '###..###########',   -- 1: a rocky nook north of the Garage (tile 18B)
    '#......#########',   -- 2: the Garage (01B) from column 2 to 7; a crate at 2,2
    '#b.....#########',   -- 3: a machine (blocking) at 2,3
    '....bb.#.......#',   -- 4: the red point's nook at 1,4 (18B); the yellow point at 4,4; the ship at 5,4 to 6,5; the back room (9 to 10) and the cantina (11 to 15)
    '....bb.#........',   -- 5: the nook reaches 1,5; the cantina's east alcove at 16,5 (Han starts there)
    '#......#........',   -- 6: the entrance at 15,6
    '#......#.......#',   -- 7: steps at 3,7; the ledge at 4,7 to 5,7 inside the door; a crate at 11,7
    '###...#....#..##',   -- 8: the south-west yard (4 to 6), the street (8 to 11) and the south-east yard (13 to 14)
    '###.d...b.....##',   -- 9: scrap (difficult) at 5,9; a wreck (blocking) at 9,9
    '###...........##',   -- 10: a green point at 4,10, a crate at 5,10, a green point at 14,10
    '#######....#####',   -- 11: the street's south end (8 to 11); a crate at 11,11
  },
  walls = {
    '6,7 S',                -- the Garage's south wall beside the door
    '10,6 E', '10,7 E',     -- the cantina's west wall by the bar, against the back room and the street corner
    '11,7 S',               -- the cantina's south wall over the street
  },
  impassable = {'4,6 S', '5,6 S', '5,7 E'}, -- the dotted red edge round the ledge inside the Garage door
  doors = {{id='garage-door', at={'4,7 S', '5,7 S'}}}, -- two squares wide, between the south-west yard and the ledge
  points = {
    {kind='entrance', at='15,6'},
    {kind='deployment', id='red', colour='red', at='1,4'},
    {kind='deployment', id='yellow', colour='yellow', at='4,4'},
    {kind='deployment', id='green-1', colour='green', at='4,10'},
    {kind='deployment', id='green-2', colour='green', at='14,10'},
    {kind='crate', at='2,2'},
    {kind='crate', at='11,7'},
    {kind='crate', at='5,10'},
    {kind='crate', at='11,11'},
    {kind='objective', id='han-start', at='16,5'}, -- where the map shows Han Solo at the start
  },
  areas = {
    -- tile 01B, less its blocking squares (the ship and the machine), so a deploy into it lists squares a figure can take
    garage = block(2, 2, 7, 7, {['2,3']=true, ['5,4']=true, ['6,4']=true, ['5,5']=true, ['6,5']=true}),
  },
  tiles = {'01B', '03B', '10B', '14B', '18B', '18B', '21B', '32B', '36B', '39B', '39B'}, -- as the guide lists them
  -- Labels the scan shows: 18B the nooks at 4,1 to 5,1 and 1,4 to 1,5; 21B the cantina; 14B the south-east yard (label at
  -- 14,10); 10B the south-west yard (label at 4,10). The others (03B, 32B, 36B, 39B) are the back room, the street and
  -- the joins; their exact squares were not needed.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -2.41, z 2.29, square 4.350, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's door, crates and points sit.",
}
-- Unsure: whether the cantina's light rail between rows 4 and 5 (columns 12 to 15) is a wall (read as decoration, no
-- dark line); whether the cantina's west side at rows 4 and 5 is open to the back room (read as open, light seams);
-- and the dotted red edge at the ledge, read as impassable edges with the steps at 3,7 as the way in.

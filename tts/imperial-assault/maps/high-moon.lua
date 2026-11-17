-- High Moon, a red side mission of the Core Set campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 8), by laying
-- a square grid over the scan (2550 by 3510 pixels): one square is about 92 pixels there, the grid's top-left corner
-- at pixel 1215,198, and the board fills 13 columns by 14 rows. Read square by square from zoomed crops; red and blue
-- outlines also picked out by colour (crops in the library's mission-reads\crops\high-moon-*.png). Walls are the thick
-- black lines; thin grey lines and the jigsaw joins are seams between tiles. Only coordinates and our own labels here.
--
-- Cross-checked on 12 November 2026: the file drawn over the scan, and the darkness across every internal edge measured
-- (a straight seam reads like the board edge, a jigsaw seam or open floor lighter). It agreed square by square; the few dark
-- edges the measure flagged are figures and the bar's dark floor, not tile rims.
--
-- North is the top of the guide's map. The mod's own High Moon model fits this grid offline, to be confirmed
-- live: see alignment below.
local function block(x1, y1, x2, y2)
  local out = {}
  for y=y1,y2 do for x=x1,x2 do out[#out+1] = x..','..y end end
  return out
end
local bar = block(10, 5, 13, 9)
for _,sq in ipairs({'12,4', '13,4', '11,10', '12,10'}) do bar[#bar+1] = sq end

IAMap.define{
  id = 'high-moon', name = 'High Moon', mission = 'high-moon',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square from zoomed crops; red, blue and dark marks also picked out by colour',
  source = 'Core Campaign Guide, page 8, read 12 November 2026',
  rows = {
    '####..#######',   -- 1: the north tip, red point at 5,1
    '###....######',   -- 2: the north yard; a crate at 7,2
    '.......######',   -- 3: the entrance at 1,3; green point at 7,3
    '.d..b..####..',   -- 4: scrap (difficult) at 2,4; a boulder (blocking) at 5,4; the Bar's north nook at 12,4 to 13,4
    '.......##....',   -- 5: the Bar's main room starts (10,5 to 13,9)
    '..#....##....',   -- 6: the street's north row, 4,6 to 7,6
    '.............',   -- 7: Jyn's square at 1,7; the comlink at 4,7; yellow point at 9,7 outside the Bar door
    '.....b.......',   -- 8: a wreck (blocking) at 6,8
    '..#....##....',   -- 9: the E-Web at 7,9
    '...#..####..#',   -- 10: the Bar's south nook at 11,10 to 12,10, a crate at 11,10
    '.......######',   -- 11: a crate at 7,11
    '.........####',   -- 12: a crate at 1,12; red point at 9,12
    '#.....b..####',   -- 13: a dome (blocking) at 7,13
    '####....#####',   -- 14: the south steps; green point at 7,14
  },
  walls = {
    '3,5 E',                                -- the west yard against the north yard's south-west corner
    '4,5 S', '5,5 S', '6,5 S', '7,5 S',     -- the street's north side, against the north yard
    '4,11 E',                               -- the south-west yard against the south track
  },
  impassable = {
    '6,2 E',                                -- a dashed red edge beside the north crate
    '5,5 E',                                -- a dashed red edge by the boulder, half hidden under the Nexu (sure: low)
    '5,11 S', '5,12 E', '5,13 E',           -- the ledge round 5,12 to 5,13, above the sunken track at 6,12 to 6,14
  },
  doors = {{id='bar-door', at={'9,7 E', '9,8 E'}}}, -- two squares wide, the Bar's west side
  points = {
    {kind='entrance', at='1,3'},
    {kind='deployment', id='red-1', colour='red', at='5,1'},
    {kind='deployment', id='red-2', colour='red', at='9,12'},
    {kind='deployment', id='green-1', colour='green', at='7,3'},
    {kind='deployment', id='green-2', colour='green', at='7,14'},
    {kind='deployment', id='yellow', colour='yellow', at='9,7'},
    {kind='crate', at='7,2'},
    {kind='crate', at='1,12'},
    {kind='crate', at='7,11'},
    {kind='crate', at='11,10'},
    {kind='token', id='comlink', colour='red', at='4,7'},   -- the Rebel mission token
    {kind='objective', id='jyn-start', at='1,7'},          -- where Jyn starts, apart from the other heroes
  },
  areas = {
    bar = bar,   -- tile 21B, the Bar (the cantina), shut off by its door
  },
  tiles = {'03B', '05B', '06B', '07B', '10B', '11B', '18B', '18B', '21B', '36B', '36B', '39B'}, -- as the guide lists them
  -- The small tile labels on the scan are hard to read (sure: low): 21B is the Bar; 07B seems to be the south-west yard
  -- (label near 4,13), 11B the west strip (1,9), 06B the south steps (8,14), and the two 36B the nooks at 8,7 to 9,8
  -- and 11,10 to 12,10. The others are not placed.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 2.13, z -2.01, square 4.550, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's Bar door, crates and deployment points sit.",
}

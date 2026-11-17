-- Friends of Old, a red side mission of the Core Set campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (page 11), by laying a
-- square grid over the scan as the Aftermath reader did: one square is about 103.4 pixels there (the faint grid lines
-- round the central pond fix it), and the board fills 10 columns by 13 rows. Walls are the black lines along tile
-- boundaries, checked by measuring how dark each grid edge is (walls and the map edge about 59 to 70 on a 0 to 255 scale,
-- the forest floor and jigsaw seams 75 and up) and by eye. Difficult terrain is the blue outline, blocking the red one.
-- Only coordinates and our own labels are here. Working crops are in the library:
-- TTS Buddy\mission-reads\crops\friends-of-old-*.png.
--
-- Cross-checked on 12 November 2026: the file drawn over the scan, and the darkness across every internal edge measured
-- (a straight seam reads like the board edge, a jigsaw seam or open floor lighter). It agreed square by square (grid
-- corner at page pixel 307,228). The wall at 8,10 E lies under two figures and could not be measured again.
--
-- North is the top of the guide's map. The north-east water (9,4, 10,4 and part of 10,3) has no blue outline on the
-- map, so it is open ground here, as is all water without an outline.
IAMap.define{
  id = 'friends-of-old', name = 'Friends of Old', mission = 'friends-of-old',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded and read square by square; walls also measured by edge darkness. Less sure: the faint blue outlines round the two water areas in the west (read square by square), and whether the north-east water (no outline seen) is difficult.',
  source = 'Core Campaign Guide, page 11, read 12 November 2026',
  rows = {
    '########..',   -- 1: the north-east spur; green point at 10,1
    '##d.......',   -- 2: water (difficult) at 3,2; token space at 4,2
    '#dd.......',   -- 3: water at 2,3 and 3,3; crate at 9,3
    '#....###..',   -- 4: crate at 5,4
    '#...####..',   -- 5
    '...#####..',   -- 6
    '..b.......',   -- 7: the great tree (blocking) at 3,7; token space at 7,7
    '.....dd...',   -- 8: the entrance at 1,8; the pond (difficult) at 6,8, 7,8 and 6,9
    '.....db...',   -- 9: the wreck in the pond (blocking) at 7,9
    'd.........',   -- 10: the south-west water starts at 1,10; crates at 4,10 and 7,10
    'dd........',   -- 11: green point at 10,11
    'ddd.......',   -- 12: token space at 10,12
    'ddd.######',   -- 13: token space at 1,13 (in the water); green point at 4,13
  },
  walls = {
    '4,7 E', '4,10 E',                      -- the clearing (5,7 to 8,10) against the west; open on rows 8 and 9
    '8,7 E', '8,10 E',                      -- the clearing against the east strip; open on rows 8 and 9
    '5,10 S', '6,10 S', '7,10 S', '8,10 S', -- the clearing's south side
    '1,9 S', '4,9 S',                       -- straight tile edges in the west; open between at 2 and 3
  },
  points = {
    {kind='entrance', at='1,8'},
    {kind='deployment', id='green-ne', colour='green', at='10,1'},
    {kind='deployment', id='green-se', colour='green', at='10,11'},
    {kind='deployment', id='green-south', colour='green', at='4,13'},
    -- The four marked spaces where the face-down mission tokens go, colours dealt at random at setup.
    {kind='token', id='space-nw', colour='neutral', at='4,2'},
    {kind='token', id='space-centre', colour='neutral', at='7,7'},
    {kind='token', id='space-se', colour='neutral', at='10,12'},
    {kind='token', id='space-sw', colour='neutral', at='1,13'},
    {kind='crate', at='9,3'},
    {kind='crate', at='5,4'},
    {kind='crate', at='4,10'},
    {kind='crate', at='7,10'},
  },
  tiles = {'04A', '05A', '06A', '07A', '09A', '11A', '12A', '14A', '17A', '17A', '18A'}, -- as the guide lists them
  -- Where the guide's labels put some of them: 18A the north-east spur (label at 9,1), 17A the north strip (near 6,3)
  -- and the east strip (near 10,6), 06A the clearing (near 5,7), 11A the east strip (near 10,7), 12A the south strip
  -- (near 8,12). The labels near 10,2 and 1,9 are too small to read with certainty, and the rest are not printed.
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x -5.46, z 2.69, square 4.850, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's crates, token spaces and deployment points sit.",
}

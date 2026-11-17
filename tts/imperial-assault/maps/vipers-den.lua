-- Viper's Den, a grey side mission of the Core campaign: its playable grid in Buddy's map format (maps/FORMAT.md).
-- Read on 12 November 2026 from the mission map in The User's copy of the Core Campaign Guide (guide page 16). The
-- page scan was gridded by finding the period and phase of its edge strength: one square is 120 pixels there, with
-- square edges at page x = 177 + 120k and y = 543 + 120k, and the board fills 16 columns by 10 rows. Each square was
-- then read by eye on the gridded scan, and the seams between rooms on a closer crop. Only coordinates and our own
-- labels are here.
--
-- Cross-checked on 12 November 2026 by a second reader, square by square on grid overlays at 1x to 2x, with a red-pixel
-- mask for red lines. Nothing needed changing. Every seam between rooms carries a jigsaw outline (open), including the
-- north-west room to the west room (rows 4/5), the west room to the south corridor (rows 8/9), the south corridor at
-- 1/2 and 6/7, and the desert joins; no seam has printed wall art, so there are no extra walls. The only red on the
-- board is the west room's partition (solid, so blocking edges) and the solid red square round the wrecked droid at
-- 9,5 (blocking terrain); there are no dotted (impassable) lines. The guide draws the E-Web's token as an oval over
-- 8,3 and 8,4, both open floor here.
--
-- North is the top of the guide's map. Its place on the mod's table: see alignment below.
IAMap.define{
  id = 'vipers-den', name = 'Viper\'s Den', mission = 'vipers-den',
  trust = 'drafted', sure = 'high',
  how = 'Campaign Guide mission map (The User\'s copy), gridded at 120 pixels a square and read square by square; cross-checked square by square on 12 November 2026 with no changes',
  source = 'Core Campaign Guide, page 16, read 12 November 2026',
  rows = {
    '###......#######',   -- 1: the north-west room (4 to 6) and the north desert (7 to 9)
    '##.......#######',   -- 2
    '##....#..#######',   -- 3: the desert narrows to 8 and 9
    '##...#....######',   -- 4: the middle desert starts (7 to 10)
    '#....#..b....###',   -- 5: the west room (2 to 5); a wrecked droid blocks 9,5; the desert reaches 13
    '#....#.......###',   -- 6
    '#....#....#..###',   -- 7: the east desert arm (12 and 13)
    '#....##..##..###',   -- 8
    '................',   -- 9: the long south corridor, indoors to 5 and desert from 6
    '................',   -- 10
  },
  blocked = {'3,6 E', '3,7 E', '4,6 S'},  -- the west room's partition (solid red lines on those edges)
  doors = {
    {id='north-door', at={'6,1 E', '6,2 E'}},   -- two squares wide, from the north-west room to the desert
    {id='south-door', at={'5,9 E', '5,10 E'}},  -- two squares wide, across the south corridor
  },
  points = {
    {kind='entrance', at='15,9'},
    {kind='deployment', id='green-north', colour='green', at='9,1'},
    {kind='deployment', id='green-east', colour='green', at='13,7'},
    {kind='deployment', id='green-south', colour='green', at='8,10'},
    {kind='deployment', id='yellow', colour='yellow', at='1,9'},
    {kind='token', id='memory-core', colour='red', at='4,5'},
    {kind='crate', at='4,1'},
    {kind='crate', at='2,6'},
    {kind='crate', at='9,6'},
    {kind='crate', at='9,10'},
  },
  tiles = {'03B', '09B', '11B', '14B', '14B', '17B', '18B', '22B', '24B', '29B', '36B', '39B', '39B'}, -- as the guide lists them
  table = nil,
  alignment = "The mod's own 3D model of this map fits this grid offline, to be confirmed live (docs/notes/imperial-assault-mod-features.md, D3): layout origin x 0.13, z -2.91, square 4.800, turn 0, 4 of 4 markers matched with no mirror. No table field is set until a live reading confirms it. Confirm it by reading where the loaded map's doors, crates and points sit.",
}

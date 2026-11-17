-- The Tutorial, the Learn to Play's first mission (the mod's "Tutorial" card in the Core story deck): its playable grid in
-- Buddy's map format (maps/FORMAT.md). Read on 17 November 2026 from the setup diagram in The User's copy of the Learn
-- to Play (its embedded image, 272 by 352 pixels, kept in the library's TTS Buddy\ltp-tutorial folder): a square grid
-- laid over it, one square about 26.5 pixels, ten columns by thirteen rows, every token falling in one square. Only
-- coordinates and our own labels are here.
--
-- North is the top of the map as the mod lays it out. The mod's Maps table has the Tutorial as a flat image (no 3D
-- model) at table position x -1.76, z -0.75, unturned, scale 28, with two doors, one crate and two terminals. Those fit
-- the Learn to Play's diagram turned half round, so this grid is the diagram turned half round: the guide's square
-- (gx, gy) is (11-gx, 14-gy) here. The heroes' rooms are at the south; the Imperial force waits in the desert at the
-- north.
--
-- Placing it on the table (not set, see alignment): the two doors fit the half turn at about 3.9 table units a square
-- across and 3.6 down, with the grid's centre near x 0.4, z 1.4; the terminal in the small room fits within a square;
-- the crate and the long hall's terminal sit 1.5 to 2 squares from where the guide puts them, so the mod's own markers
-- may be placed by eye. Check on a live load before setting `table`.
IAMap.define{
  id = 'tutorial', name = 'Tutorial', mission = 'tutorial',
  trust = 'drafted', sure = 'medium',
  how = 'Learn to Play setup diagram (The User\'s copy), its embedded image gridded at about 26.5 pixels a square and read square by square, then turned half round to the mod\'s orientation',
  source = 'Learn to Play, Tutorial Setup diagram (page 4), read 17 November 2026; the mod\'s Maps table entry for the Tutorial',
  rows = {
    '......####',   -- 1: the desert's far edge; stormtrooper at 6,1
    '......####',   -- 2: stormtroopers at 5,2 and 6,2, the elite Probe Droid at 4,2, the Imperial Officer at 3,2
    '.........#',   -- 3: the E-Web Engineer is drawn over 5,3 and 6,3
    '..........',   -- 4: the desert's full width
    '##..##....',   -- 5: the sand below the long hall's door (3 and 4); the west desert (7 to 10)
    '##..###...',   -- 6: the long hall starts (3 and 4); the west desert narrows (8 to 10)
    '##..####..',   -- 7: the sand below the small room's door (9 and 10)
    '##........',   -- 8: the long hall (3, 4), the main room (5 to 8) and the small room (9, 10)
    '##........',   -- 9
    '##........',   -- 10
    '##..#..###',   -- 11: the long hall (3, 4) and the north room's stub (6, 7)
    '##..#..###',   -- 12
    '##..#..###',   -- 13: the far end: a terminal at 3,13, the crate at 7,13
  },
  walls = {
    '4,8 E',   -- the long hall against the main room at its last row (open at rows 9 and 10, where the tiles join)
    '8,8 E',   -- the main room against the small room at its last row (open at rows 9 and 10)
  },
  doors = {
    {id='door-west', at={'3,5 S', '4,5 S'}},   -- two squares wide, from the long hall out to the desert
    {id='door-east', at={'9,7 S', '10,7 S'}},  -- two squares wide, from the small room out to the desert
  },
  reachFrom = '5,4', -- no entrance: the heroes start on their own squares
  points = {
    {kind='terminal', id='terminal-1', at='10,10'},  -- in the small room's far corner
    {kind='terminal', id='terminal-2', at='3,13'},   -- at the far end of the long hall
    {kind='crate', id='crate', at='7,13'},           -- at the far end of the north room's stub
    {kind='objective', id='start-fenn', at='10,8'},
    {kind='objective', id='start-gaarkhan', at='9,9'},
    {kind='objective', id='start-jyn', at='4,9'},
    {kind='objective', id='start-diala', at='3,8'},
  },
  areas = {
    ['probe-start'] = {'4,2'},          -- where the elite Probe Droid stands with three or four heroes
    ['eweb-start'] = {'5,3', '6,3'},    -- where the E-Web Engineer stands with four heroes
  },
  -- Read as floor: the console drawn over 6,8 and 6,9 in the main room (it straddles the line with column 7, with no
  -- terrain outline) and the wooden scaffold over 1,3 to 2,4 in the desert (no outline at this size). Sure: medium.
  tiles = nil, -- the Learn to Play's diagram prints no tile labels
  table = nil,
  alignment = 'Not set. The mod draws the Tutorial as one flat image (Maps table: x -1.76, z -0.75, unturned, scale 28). Its two doors fit this grid at about 3.9 table units a square across and 3.6 down, centre near x 0.4, z 1.4; one terminal fits; the crate and the other terminal sit 1.5 to 2 squares off. Settle it on a live load.',
}

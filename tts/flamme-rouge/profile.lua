-- Our own description of the Flamme Rouge [ENG] [RUS] Workshop table (Workshop ID 1203556563), measured from the
-- cached save and its images on 10 November 2026. Nothing here is copied from the mod: GUIDs, positions, our
-- measurements of where squares sit on each tile image, and the card ID to value map read off the card sheets.
FlammeRougeProfile = {
  id = 'flamme-rouge-workshop-1203556563',
  workshopId = '1203556563',
  seats = {'Blue', 'Red', 'Brown', 'Green'},
  -- Buddy sits directly across the table from the human.
  opposite = {Blue='Brown', Brown='Blue', Red='Green', Green='Red'},
  seatTeam = {Blue='blue', Red='red', Brown='black', Green='green'},
  -- Hand zones from the save, used when the live table can't report one.
  hands = {
    Blue = {x=-16.38, y=4.41, z=27.71, rotY=180.17},
    Red = {x=16.49, y=4.41, z=27.86, rotY=180.17},
    Brown = {x=-16.64, y=4.41, z=-27.87, rotY=359.9},
    Green = {x=18.15, y=4.41, z=-27.90, rotY=359.9},
  },
  -- Per team: the locked board, each rider's figurine and deck, and spots worked out from the deck positions.
  -- A commit spot sits 3.3 towards the track from the deck (where the figurine started) and a recycle spot
  -- 4.1 away from the track, just off the board. Played cards go to the team's discard spot.
  teams = {
    blue = {label='Blue', board='844a47', toward=-1, discard={x=-6.8, z=18.6},
      R = {figurine='46a058', deck='132dfd', deckPos={x=-19.45, z=18.61}, start={x=-19.48, z=15.71}},
      S = {figurine='e64389', deck='b2dd8c', deckPos={x=-13.22, z=18.60}, start={x=-12.97, z=15.61}}},
    red = {label='Red', board='1ea711', toward=-1, discard={x=7.0, z=18.8},
      R = {figurine='774445', deck='cc656c', deckPos={x=13.60, z=18.86}, start={x=13.65, z=15.98}},
      S = {figurine='c64aa4', deck='7f1879', deckPos={x=19.87, z=18.82}, start={x=20.00, z=15.91}}},
    black = {label='Black', board='7f9b46', toward=1, discard={x=-6.9, z=-20.2},
      R = {figurine='8f9e93', deck='d7275f', deckPos={x=-13.44, z=-20.30}, start={x=-13.37, z=-16.85}},
      S = {figurine='7d92b6', deck='42a980', deckPos={x=-19.66, z=-20.20}, start={x=-19.82, z=-16.90}}},
    green = {label='Green', board='b74a50', toward=1, discard={x=8.3, z=-19.9},
      R = {figurine='5774f5', deck='ac6543', deckPos={x=20.91, z=-19.96}, start={x=21.00, z=-17.11}},
      S = {figurine='f5d04e', deck='f34152', deckPos={x=14.70, z=-19.92}, start={x=14.64, z=-17.15}}},
  },
  commitOffset = 3.3,
  recycleOffset = 4.1,
  tableY = 1.06,
  exhaustion = {
    R = {deck='c76457', pos={x=-3.73, z=13.11}, cardId=500},
    S = {deck='5f23f9', pos={x=1.02, z=13.07}, cardId=601},
  },
  -- Card IDs: sheet number * 100 + position on the sheet. The Rouleur sheet (1xx) and Sprinteur sheet (7xx) each
  -- hold five cards per team in the order black, blue, green, red. Confirmed from the cached card sheet images:
  -- black Rouleur cards are laid out 7, 3, 4, 5, 6, every other block runs in value order.
  cardBlocks = {
    {first=100, team='black', kind='R', values={7,3,4,5,6}},
    {first=105, team='blue', kind='R', values={3,4,5,6,7}},
    {first=110, team='green', kind='R', values={3,4,5,6,7}},
    {first=115, team='red', kind='R', values={3,4,5,6,7}},
    {first=700, team='black', kind='S', values={2,3,4,5,9}},
    {first=705, team='blue', kind='S', values={2,3,4,5,9}},
    {first=710, team='green', kind='S', values={2,3,4,5,9}},
    {first=715, team='red', kind='S', values={2,3,4,5,9}},
    {first=500, team='exhaustion', kind='R', values={2}},
    {first=601, team='exhaustion', kind='S', values={2}},
  },
  -- Where squares sit on each tile image, in image pixels (u right, v down), with the direction of travel.
  -- Travel enters each tile at its tab and leaves at its notch. Lane 1 is the right-hand lane, laneOffsetPx
  -- either side of the road's centre line. Left-hand turns are mirror images of right-hand turns.
  laneOffsetPx = 94.5,
  shapes = {
    start = {w=791, h=2315, squares={{394,226,0,1},{394,604.5,0,1},{394,984,0,1},{394,1363.75,0,1},{394,1742.5,0,1},{394,2121.5,0,1}}},
    straight = {w=791, h=2433, squares={{394.5,2088.35,0,-1},{394.5,1709.05,0,-1},{394.5,1329.75,0,-1},{394.5,950.45,0,-1},{394.5,571.15,0,-1},{394.5,191.85,0,-1}}},
    sharpRight = {w=1122, h=992, squares={{374.4,439.2,0.924,0.383},{678.3,743.1,0.383,0.924}}},
    sharpLeft = {w=1122, h=992, mirrorOf='sharpRight'},
    wideLeft = {w=1004, h=1098, squares={{567,462,-0.556,0.831},{403,857,-0.056,0.998}}},
    wideRight = {w=1004, h=1098, mirrorOf='wideLeft'},
  },
  -- Avenue Corso Paseo as laid out in the save: tiles a to u, lower-case faces (catalogue left column), locked.
  tiles = {
    {letter='a', guid='b86d5a', shape='start', x=20.25, z=8.39, rotY=269.88, rotZ=0, scale=2.06},
    {letter='b', guid='f9f35d', shape='straight', x=7.79, z=8.35, rotY=89.97, rotZ=0, scale=2.06},
    {letter='c', guid='38eda2', shape='straight', x=-4.82, z=8.35, rotY=90.01, rotZ=0, scale=2.06},
    {letter='d', guid='96e8da', shape='straight', x=-17.40, z=8.35, rotY=90.01, rotZ=180, scale=2.06},
    {letter='e', guid='a8f255', shape='sharpLeft', x=-26.24, z=7.80, rotY=180.01, rotZ=0, scale=1.53},
    {letter='f', guid='90c824', shape='straight', x=-27.09, z=-0.71, rotY=359.98, rotZ=0, scale=2.06},
    {letter='g', guid='ef3544', shape='sharpLeft', x=-26.59, z=-9.62, rotY=89.98, rotZ=0, scale=1.56},
    {letter='h', guid='e15555', shape='wideLeft', x=-22.17, z=-10.27, rotY=44.94, rotZ=0, scale=1.56},
    {letter='i', guid='e7de40', shape='sharpLeft', x=-18.50, z=-6.73, rotY=315.43, rotZ=0, scale=1.56},
    {letter='j', guid='6e0da1', shape='sharpRight', x=-20.90, z=-2.40, rotY=45.25, rotZ=0, scale=1.56},
    {letter='k', guid='098542', shape='wideRight', x=-18.20, z=1.21, rotY=90.19, rotZ=0, scale=1.56},
    {letter='l', guid='91a071', shape='straight', x=-9.51, z=1.73, rotY=269.97, rotZ=0, scale=2.03},
    {letter='m', guid='df10a7', shape='straight', x=2.86, z=1.57, rotY=271.21, rotZ=0, scale=2.06},
    {letter='n', guid='6479d3', shape='straight', x=15.42, z=1.27, rotY=271.39, rotZ=0, scale=2.06},
    {letter='o', guid='bb5d9b', shape='sharpRight', x=24.25, z=0.56, rotY=181.37, rotZ=0, scale=1.56},
    {letter='p', guid='711867', shape='sharpRight', x=24.51, z=-4.22, rotY=271.15, rotZ=0, scale=1.56},
    {letter='q', guid='239d1e', shape='wideLeft', x=20.06, z=-5.23, rotY=225.32, rotZ=0, scale=1.56},
    {letter='r', guid='339d7a', shape='wideRight', x=16.19, z=-8.05, rotY=270.32, rotZ=0, scale=1.56},
    {letter='s', guid='eecb53', shape='wideRight', x=11.43, z=-8.45, rotY=314.71, rotZ=0, scale=1.56},
    {letter='t', guid='937ed2', shape='wideLeft', x=7.59, z=-5.61, rotY=269.73, rotZ=0, scale=1.56},
    {letter='u', guid='0401b8', shape='straight', x=-1.22, z=-5.11, rotY=89.69, rotZ=0, scale=2.06},
  },
}

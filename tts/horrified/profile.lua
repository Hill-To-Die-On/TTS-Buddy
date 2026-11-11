-- DRAFTED table profile for Horrified - All Versions + Krampus Expansion - HD (Workshop 3455832020), Universal
-- Monsters set. Our own description of the table, worked out on 11 November 2026 from a survey of the live table
-- (TTS 14.2.2, set unpacked, game not started) and the cached save, which was read but not copied. Nothing here is
-- copied from the mod: GUIDs, positions and our reading of what each object is.
--
-- Every mapping says how it was worked out and how sure it is:
--   how  = 'name' (nickname or description), 'position' (where it sits), 'script' (what the mod's scripts do with
--          it), 'snaps' (its snap points), 'rulebook' (matches the rulebook in the mod), or several of these.
--   sure = 'high', 'medium' or 'low'.
-- Trust level of the whole profile: drafted. Nothing has been checked by playing yet.
HorrifiedProfile = {
  id = 'horrified-workshop-3455832020-universal',
  workshopId = '3455832020',
  set = 'Universal Monsters',
  trust = 'drafted',
  surveyed = '2026-11-11',
  -- Game data read from the cached images, and the rules logic built on it. Both drafted until a game is played.
  data = {file='tts/horrified/data.lua', trust='drafted'},
  rules = {file='tts/horrified/rules.lua', trust='drafted', heroes={min=1, max=5}, tests='test/horrified-rules.lua',
    note='covers setup, every hero action and special, Perks, the Monster Phase (cards, dice, strikes, powers), Terror, Items, Villagers, and winning and losing; not yet played'},
  players = {min=1, max=5},

  -- How the mod sets the game up. Buddy calls the same functions a person's clicks call, and waits for them.
  setup = {
    box = {guid='b3e76f', how='name', sure='high', note='bag "Horrified Universal Monsters"; the four other sets have their own bags'},
    unpack = {object='b3e76f', call='buttonClick_place', how='script', sure='high',
      note='the bag\'s right-click "Play Universal". Places all 77 pieces at remembered spots, parks the other bags off the table and makes every seated player a spectator (Global makeAllPlayersSpectators).'},
    start = {global='globalStartGameU', controller='e866a5', call='startgame', how='script', sure='high',
      note='the "Start Game" button the mod shows after unpacking. Shuffles the item bag and draws 12 items onto the teleporter, shuffles the Monster and Perk decks, and deals one Perk card to each seated player only (an empty Buddy seat gets none).'},
    notReplicated = 'Choosing the Monsters, placing their pieces and moving the Frenzy marker are left to the players.',
  },

  board = {guid='e866a5', how='script+snaps', sure='high', note='locked tile at the table centre, scale 17, 8 snap points; also the game controller (startgame)'},

  -- The mod puts every hero at a seat of its own colour, so a player plays the hero at their seat.
  -- Heroes' colours, actions and starting places are from the rulebook; their figures and badges by position.
  seats = {
    Yellow = {hero='archaeologist', hand={x=0, z=-36}, badge='a4db5a', how='position+rulebook', sure='high'},
    Blue = {hero='scientist', hand={x=-48.6, z=-16}, badge='2bf166', how='position+rulebook', sure='medium'},
    Orange = {hero='inspector', hand={x=48.6, z=-16}, badge='9ae9ac', how='position+rulebook', sure='high'},
    Pink = {hero='courier', hand={x=48.6, z=7.27}, badge='81a738', how='position+rulebook', sure='high'},
    Green = {hero='explorer', hand={x=-25.88, z=-36}, badge='a78e21', how='position+rulebook', sure='high'},
    Red = {hero='mayor', hand={x=26.34, z=-36}, badge='4b273b', how='position+rulebook', sure='high'},
    Purple = {hero='professor', hand={x=-48.6, z=8.32}, badge='0692f5', how='position+rulebook', sure='medium'},
    Teal = {hero=nil, hand={x=-9951.4, z=-16}, how='position', sure='high', note='hand zone parked off the table: not a seat'},
  },
  heroes = {
    archaeologist = {name='Archaeologist', figure='ced2f3', actions=4, start='Docks', how='name+script', sure='high'},
    scientist = {name='Scientist', figure='1441ee', actions=4, start='Institute', how='position+script', sure='medium', note='unnamed figure; Blue seat, teleports to the Institute'},
    inspector = {name='Inspector', figure='d9c2f4', actions=4, start='Precinct', how='name+script', sure='high'},
    courier = {name='Courier', figure='3ec9b7', actions=4, start='Shop', how='name+script', sure='medium', note='start from the teleporter spot; the badge text was not legible'},
    explorer = {name='Explorer', figure='29d073', actions=3, start='Camp', how='name+script', sure='high'},
    mayor = {name='Mayor', figure='aa65d8', actions=5, start='Theatre', how='name+script', sure='medium', note='start from the teleporter spot'},
    professor = {name='Professor', figure='49fc59', actions=4, start='Hospital', how='position+script', sure='medium', note='unnamed figure; Purple seat'},
  },

  -- Monster figures by name; mats by position under each figure, backed by their snap points.
  monsters = {
    dracula = {name='Dracula', figure='755906', mat='613d1e', frenzyOrder=1, how='name; mat by position+snaps (4 coffin spots)', sure='high'},
    mummy = {name='The Mummy', figure='456860', mat='c89da1', frenzyOrder=2, how='name; mat by position', sure='medium'},
    frankenstein = {name='Frankenstein', figure='13ae73', mat='f4adee', frenzyOrder=3, how='name; mat by position+script (movebox "frankmat")', sure='high'},
    bride = {name='Bride of Frankenstein', figure='7baa5a', mat='f4adee', frenzyOrder=3, how='name', sure='high', note='shares the Frankenstein mat; never frenzied'},
    creature = {name='The Creature From The Black Lagoon', figure='779414', mat='6e09f6', frenzyOrder=4, how='name; mat by position+snaps (20 lagoon spots)', sure='high'},
    wolfman = {name='The Wolfman', figure='07316b', mat='70226e', frenzyOrder=5, how='name; mat by position+snaps (7)', sure='medium'},
    invisibleman = {name='The Invisible Man', figure='fee846', mat='42fc89', frenzyOrder=6, how='name; mat by position+snaps (5 evidence spots)', sure='high'},
  },
  monsterTokens = {
    coffins = {guids={'196294', '3fc3a2', '596b88', '6eb916'}, how='position (row of four by the Dracula mat)', sure='medium'},
    scarabs = {guids={'18290b', '2d098e', '2ed0fe', '82ebcf', 'c6a332', 'fd2451'}, how='position (six by the Mummy mat)', sure='medium'},
    soulSign = {guid='674999', how='name', sure='high'},
    boat = {guid='daf902', how='position (unnamed figure by the Creature mat)', sure='medium'},
    frankensteinDial = {guid='32203d', how='script (movebox "frankdial")', sure='high'},
    brideDial = {guid='9743e9', how='script (movebox "bridedial")', sure='high'},
    unsure = {guids={'32b3cd', '0d2cf4', '37aeb2', '5cef45', '7f9e41', 'ca071a'}, how='position', sure='low',
      note='by the Wolf Man and Invisible Man mats: probably the Hunted emblem, the Cure and the four location overlays; needs their images'},
  },

  -- Villagers by name; the description is the safe place. "appears" is where the mod's teleporter puts them, which
  -- matches the Monster card that places each of them (see data.lua).
  villagers = {
    {name='Dr. Cranley', guid='ed3619', safe='Precinct', appears='Laboratory', how='name+script', sure='high'},
    {name='Dr. Reed', guid='e54666', safe='Camp', appears='Institute', how='name+script', sure='high'},
    {name='Elizabeth', guid='f9f837', safe='Tower', appears='Mansion', how='name+script', sure='high'},
    {name='Fritz', guid='0ebfa4', safe='Institute', appears='Tower', how='name+script', sure='high'},
    {name='Lucy', guid='f82b0d', safe='Mansion', appears='Theatre', how='name+script', sure='high'},
    {name='Maleva', guid='205744', safe='Shop', appears='Camp', how='name+script+card 10813', sure='high'},
    {name='Maria', guid='1589e8', safe='Camp', appears='Barn', how='name+script+rulebook', sure='high'},
    {name='Prof. Pearson', guid='31e0d2', safe='Museum', appears='Cave', how='name+script+card 10822', sure='high'},
    {name='Renfield', guid='3dad66', safe='Hospital', appears='Docks', how='name+script+rulebook', sure='high'},
    {name='Wilbur & Chick', guid='3347c4', safe='Dungeon', appears='Shop', how='name+script+card 10812', sure='high'},
  },

  markers = {
    terror = {guid='2f54e1', how='name', sure='high', note='track 0 to the skull on the board; solo starts at 3'},
    frenzy = {guid='c812e0', how='name', sure='high'},
  },
  decks = {
    monster = {guid='80e705', cards=30, how='name', sure='high', note='cards are unnamed; data.lua maps each card ID to what it does'},
    perk = {guid='7dd5b9', cards=20, how='name', sure='high', note='cards are unnamed; data.lua maps each card ID to what it does'},
  },
  items = {
    bag = {guid='b43b57', count=60, how='name+script', sure='high', note='refills itself from the discard bin when emptied'},
    discard = {guid='44fcaf', how='name+script', sure='high'},
    -- Each item token is named, with its location as its description. Colours come from the teleporter script's
    -- variable names. Colour and strength are only known for the ten kinds the rulebook pictures (data.lua items);
    -- the token images were never cached because the bag was not opened, so the rest need the tokens seen live.
    -- The tokens carry no data of their own (no GM notes, value or tags), so Buddy cannot read a strength off the table.
    strengthsKnown = {Torch=5, Pitchfork=4, ['Bear Trap']=4, Knife=3, Kite=1, Experiment=2, Searchlight=2, Crucifix=4, Garlic=2, Flower=2},
    strengthsHow = 'rulebook pictures and examples', strengthsSure = 'high',
  },
  -- The 60 item tokens: name and place from the token, colour from the teleporter's variable names (for example
  -- umitemtokenblue7), x,z the spot the teleporter drops it on. One Anatomy Text has no place written; its spot is
  -- at the Institute. Strengths are in data.lua where known.
  itemTokens = {
    how = 'save: token name and description, teleporter script spots and variable names', sure = 'high',
    {guid='229f8b', name='Research', place='Tower', colour='blue', x=12.65, z=6.77},
    {guid='5d3b3b', name='Anatomy Text', place='Institute', colour='blue', x=12.37, z=-12.29},
    {guid='ef3ff5', name='Kite', place='Tower', colour='blue', x=10.36, z=6.51},
    {guid='3e2d7d', name='Bear Trap', place='Shop', colour='red', x=0.31, z=-2.76},
    {guid='efe20a', name='Tablet', place='Museum', colour='yellow', x=-11.29, z=-7.34},
    {guid='062963', name='Rapier', place='Theatre', colour='red', x=2.89, z=3.94},
    {guid='97ccda', name='Rotenone', place='Institute', colour='blue', x=8.73, z=-12.03},
    {guid='9145f4', name='Flower', place='Docks', colour='yellow', x=15.12, z=-0.33},
    {guid='94dc18', name='Wine', place='Church', colour='yellow', x=0.26, z=-9.04},
    {guid='988239', name='Anatomy Text', place='Institute', colour='blue', x=8.54, z=-13.10},
    {guid='8575d6', name='Garlic', place='Inn', colour='yellow', x=3.54, z=10.54},
    {guid='bfaf0a', name='Pistol', place='Precinct', colour='red', x=-3.06, z=12.33},
    {guid='3dcbef', name='Centrifuge', place='Laboratory', colour='blue', x=4.59, z=-9.00},
    {guid='c9b38f', name='Charm', place='Camp', colour='yellow', x=-7.82, z=8.31},
    {guid='a7907c', name='Tarot Deck', place='Camp', colour='yellow', x=-8.22, z=11.24},
    {guid='92a4b8', name='Mirrored Box', place='Mansion', colour='yellow', x=-6.04, z=0.73},
    {guid='668233', name='Silver Cane', place='Shop', colour='red', x=3.88, z=-4.28},
    {guid='3c2e62', name='Pistol', place='Precinct', colour='red', x=-4.12, z=12.35},
    {guid='8cf832', name='Centrifuge', place='Laboratory', colour='blue', x=4.27, z=-7.92},
    {guid='312757', name='Shovel', place='Graveyard', colour='red', x=4.81, z=-12.69},
    {guid='424850', name='Crucifix', place='Church', colour='yellow', x=-3.45, z=-9.10},
    {guid='6b8e4a', name='Wolfsbane', place='Camp', colour='yellow', x=-7.46, z=9.35},
    {guid='d4887e', name='Crucifix', place='Church', colour='yellow', x=-0.56, z=-8.20},
    {guid='38c128', name='Violin', place='Camp', colour='yellow', x=-7.48, z=10.45},
    {guid='11ef47', name='Fossil', place='Camp', colour='blue', x=-10.13, z=11.06},
    {guid='763dd7', name='Pitchfork', place='Barn', colour='red', x=10.16, z=12.15},
    {guid='02479d', name='Dart', place='Inn', colour='red', x=2.71, z=13.36},
    {guid='7d8ff1', name='Stake', place='Abbey', colour='yellow', x=-14.20, z=-1.32},
    {guid='de68d4', name='Dart', place='Inn', colour='red', x=3.73, z=12.44},
    {guid='9f6450', name='Analysis', place='Institute', colour='blue', x=11.35, z=-11.36},
    {guid='586379', name='Telescope', place='Mansion', colour='blue', x=-5.41, z=-0.38},
    {guid='6496c5', name='Fire Poker', place='Mansion', colour='red', x=-8.69, z=1.13},
    {guid='88d8c4', name='Torch', place='Barn', colour='red', x=6.88, z=11.43},
    {guid='886801', name='Experiment', place='Laboratory', colour='blue', x=8.06, z=-6.58},
    {guid='12ec48', name='Stake', place='Abbey', colour='yellow', x=-12.89, z=-1.16},
    {guid='990845', name='Flower', place='Docks', colour='yellow', x=14.34, z=0.82},
    {guid='c2c684', name='Garlic', place='Inn', colour='yellow', x=4.09, z=11.44},
    {guid='489591', name='Searchlight', place='Precinct', colour='blue', x=-1.79, z=11.48},
    {guid='bc4254', name='Research', place='Tower', colour='blue', x=9.67, z=5.65},
    {guid='853604', name='Scroll of Thoth', place='Museum', colour='yellow', x=-11.12, z=-8.46},
    {guid='0a48e1', name='Wolfsbane', place='Camp', colour='yellow', x=-9.14, z=11.44},
    {guid='d74063', name='Canopic Jar', place='Museum', colour='yellow', x=-7.66, z=-8.96},
    {guid='c6e7b3', name='Speargun', place='Institute', colour='red', x=11.35, z=-14.61},
    {guid='5fa869', name='Rifle', place='Barn', colour='red', x=9.06, z=12.79},
    {guid='695a3c', name='Camera', place='Laboratory', colour='blue', x=8.45, z=-7.87},
    {guid='b642bf', name='Knife', place='Docks', colour='red', x=12.35, z=-1.48},
    {guid='f6f510', name='Rapier', place='Theatre', colour='red', x=6.42, z=3.84},
    {guid='063c94', name='Kite', place='Tower', colour='blue', x=13.05, z=4.49},
    {guid='3e305d', name='Knife', place='Docks', colour='red', x=11.84, z=-0.30},
    {guid='e20c73', name='Cosmic Ray Diffuser', place='Tower', colour='blue', x=11.53, z=6.94},
    {guid='cab42f', name='Experiment', place='Laboratory', colour='blue', x=7.15, z=-6.14},
    {guid='5b23fe', name='Fire Poker', place='Mansion', colour='red', x=-9.28, z=0.27},
    {guid='a6c59c', name='Pitchfork', place='Barn', colour='red', x=7.82, z=12.48},
    {guid='3888fc', name='Torch', place='Barn', colour='red', x=10.63, z=11.02},
    {guid='7886fa', name='Wine', place='Church', colour='yellow', x=-3.44, z=-10.17},
    {guid='7ae373', name='Analysis', place='Institute', colour='blue', x=10.07, z=-14.80},
    {guid='9d9071', name='Mirrored Box', place='Mansion', colour='yellow', x=-8.87, z=-1.85},
    {guid='2f1f64', name='Monocane Mixture', place='Inn', colour='blue', x=0.60, z=12.72},
    {guid='a5695a', name='Nebularium', place='Tower', colour='blue', x=13.18, z=5.64},
    {guid='6475b6', name='Shovel', place='Graveyard', colour='red', x=3.91, z=-11.76},
  },
  villagerDiscard = {guid='d3fb54', how='name', sure='high'},
  dice = {guids={'25b383', '2d8e35', '7454e8'}, faces='each die: three Hit faces (one spelled "HIt"), two Miss, one Monster Power (save rotation values; named faces seen live)', how='name+position', sure='high'},
  -- Clockwise seat order (TTS's own colour order round the table), used for turn order.
  seatOrder = {colours={'Red','Yellow','Green','Blue','Purple','Pink','Orange'}, how='badge positions round the table (live survey), clockwise seen from above', sure='medium',
    note='badges: Red, Yellow, Green along the near side right to left, Blue and Purple up the left, Pink and Orange down the right'},
  -- Where things sit after unpacking (live survey, 11 November).
  spots = {
    how = 'live survey positions after unpacking', sure = 'high',
    monsterDiscard = {x=15.65, z=18.95, guid='376c86', note='locked card with a snap point right of the decks'},
    perkDiscard = {x=12.88, z=18.95, guid='88cfff', note='locked card with a snap point right of the decks'},
    dice = {{x=3.85, z=17.66}, {x=4.71, z=17.69}, {x=5.58, z=17.69}},
    tableY = 1.6,
  },
  -- The Terror track on the board: box 0 is where the marker sat at setup; the others follow the board image's spacing.
  terrorTrack = {how='marker position on 0 (live) plus the box spacing on the board image', sure='medium',
    {x=-14.89, z=15.17}, {x=-12.90, z=15.13}, {x=-10.91, z=15.09}, {x=-8.92, z=15.05}, {x=-6.93, z=15.01}, {x=-4.94, z=14.97}, {x=-2.95, z=14.93}, {x=-0.96, z=14.89}},
  teleporter = {zone='d26c4d', model='d319f6', how='script', sure='high',
    note='dropping a hero, villager or item token into the zone moves it to that piece\'s fixed spot (its start, its arrival place or its location)'},
  rulebook = {pdf='694ddb', url='https://steamusercontent-a.akamaihd.net/ugc/32194756038560838/E7C7F3A83EEA216BACDA974D95E6257AE04F531D/', how='survey', sure='high'},

  -- Board places in world coordinates. From the item tokens' fixed spots (averaged per location), the heroes'
  -- starting spots and two villager arrival spots. The rest, and which spaces join which, are in data.lua (board).
  locations = {
    Abbey = {x=-13.54, z=-1.24, how='script', sure='high'},
    Barn = {x=8.91, z=11.97, how='script', sure='high'},
    Camp = {x=-8.38, z=10.31, how='script', sure='high'},
    Church = {x=-1.80, z=-9.13, how='script', sure='high'},
    Docks = {x=13.41, z=-0.32, how='script', sure='high'},
    Graveyard = {x=4.36, z=-12.22, how='script', sure='high'},
    Inn = {x=2.93, z=12.10, how='script', sure='high'},
    Institute = {x=10.77, z=-13.02, how='script', sure='high'},
    Laboratory = {x=6.50, z=-7.50, how='script', sure='high'},
    Mansion = {x=-7.66, z=-0.02, how='script', sure='high'},
    Museum = {x=-10.02, z=-8.25, how='script', sure='high'},
    Precinct = {x=-2.99, z=12.05, how='script', sure='high', note='two of its items spell it "Pricinct"'},
    Shop = {x=2.09, z=-3.52, how='script', sure='high'},
    Theatre = {x=4.66, z=3.89, how='script', sure='high'},
    Tower = {x=11.74, z=6.00, how='script', sure='high'},
    Hospital = {x=-4.04, z=-13.82, how='script+rulebook', sure='medium', note='the Professor starts here'},
    Cave = {x=-14.38, z=8.68, how='script', sure='low', note='a villager\'s arrival spot west of the Camp'},
    Dungeon = {x=14.78, z=12.05, how='board image fitted to the item spots', sure='medium', note='top right of the board'},
    Crypt = {x=-14.46, z=-9.22, how="script (Dracula's teleporter spot)", sure='high', note='bottom left of the board'},
    Lagoon = {water=true, x=-11.34, z=4.17, how="script (the Creature's teleporter spot)", sure='high', note='water; only the Creature goes there'},
    River = {water=true, x=-0.67, z=3.15, how='board image fitted to the item spots', sure='medium', note='water'},
    Waterfront = {water=true, x=13.71, z=-5.55, how='board image fitted to the item spots', sure='medium', note='water'},
  },

  notebook = {'How to Use the Mod', 'American Monsters', 'Greek Monsters', 'Universal Monsters', 'World of Monsters', 'Krampus Expansion'},
  unidentified = {
    {guids={'1399fc', '14e8c5', '24d201', '9d2501', 'a2a3fd', 'b906c4', 'e0e201'}, note='one token at each hero seat: probably reference cards made as tokens'},
    {guids={'376c86', '88cfff'}, note='locked cards with one snap point each beside the decks: probably discard spots'},
    {guids={'dac053'}, note='face-down card by the Frankenstein mat: both its sides are the shared Monster mat back, which carries the Monster setup steps; the rulebook has players read setup off a spare mat back'},
  },
}

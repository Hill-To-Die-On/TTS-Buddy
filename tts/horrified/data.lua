-- Horrified, Universal Monsters: game data in Buddy's own words and numbers.
-- Worked out on 11 November 2026 by viewing the Workshop mod's cached images (card sheets, board, Monster mats)
-- and the rulebook PDF. Nothing here is copied from them: card IDs are the mod's, the rest is our own description.
-- Every block says how it was worked out and how sure it is. Trust stays 'drafted' until a game is played.
HorrifiedData = {
  trust = 'drafted',

  -- The board. 'place' = a named location, 'street' = an unnamed lit space where roads meet,
  -- 'bridge' = a lit space over the river (people cross the river only here), 'water' = Creature only.
  -- x,z are world positions: the profile's measured item spots where we have them, otherwise the board image
  -- fitted to those spots (worst error 1.2 units on the named places).
  board = {
    how = 'board image, checked against the rulebook examples (Theatre-East Bridge, Theatre-Barn, Theatre-Tower-Dungeon, Docks-Tower, West Bridge-North Junction-Inn, Laboratory-Shop and Laboratory-Institute all appear in them)',
    sure = 'high',
    spaces = {
      Abbey = {kind='place'}, Barn = {kind='place'}, Camp = {kind='place'}, Cave = {kind='place'},
      Church = {kind='place'}, Crypt = {kind='place', x=-14.46, z=-9.22, note="Dracula's teleporter spot"}, Docks = {kind='place'},
      Dungeon = {kind='place', x=14.78, z=12.05}, Graveyard = {kind='place'}, Hospital = {kind='place'},
      Inn = {kind='place'}, Institute = {kind='place'}, Laboratory = {kind='place'}, Mansion = {kind='place'},
      Museum = {kind='place'}, Precinct = {kind='place'}, Shop = {kind='place'}, Theatre = {kind='place'},
      Tower = {kind='place'},
      ['North Junction'] = {kind='street', x=-0.77, z=8.18, note='the round space with a bell post, where the Precinct and Inn roads meet'},
      ['South Junction'] = {kind='street', x=-4.59, z=-2.67, note='the round space with a lamp post south of the Mansion'},
      ['West Bridge'] = {kind='bridge', x=-5.92, z=6.89, note='between the Camp road and the Mansion'},
      ['East Bridge'] = {kind='bridge', x=6.49, z=1.22, note='between the Theatre and the Shop'},
      Lagoon = {kind='water', x=-11.34, z=4.17, note="the Creature's teleporter spot"}, River = {kind='water', x=-0.67, z=3.15},
      Waterfront = {kind='water', x=13.71, z=-5.55},
    },
    -- Lit paths: anyone may use them.
    paths = {
      {'Cave','Camp'}, {'Camp','West Bridge'}, {'Precinct','North Junction'}, {'Inn','North Junction'},
      {'West Bridge','North Junction'}, {'North Junction','Theatre'}, {'Barn','Theatre'}, {'Theatre','Tower'},
      {'Tower','Dungeon'}, {'Tower','Docks'}, {'Theatre','East Bridge'}, {'East Bridge','Shop'},
      {'West Bridge','Mansion'}, {'Mansion','Abbey'}, {'Abbey','Crypt'}, {'Mansion','South Junction'},
      {'South Junction','Museum'}, {'South Junction','Church'}, {'South Junction','Shop'},
      {'Shop','Laboratory'}, {'Laboratory','Institute'}, {'Church','Hospital'}, {'Church','Graveyard'},
    },
    -- Water paths: only the Creature uses them (and the water spaces they join).
    waterPaths = {
      {'Lagoon','Cave'}, {'Lagoon','Abbey'}, {'Lagoon','West Bridge'}, {'River','West Bridge'},
      {'River','East Bridge'}, {'Waterfront','East Bridge'}, {'Waterfront','Docks'}, {'Waterfront','Institute'},
    },
    unsure = {
      'The Barn road meets the Theatre where the Tower road leaves it, so Barn-Tower might also be a path; read as Barn-Theatre only (the rulebook example uses Barn-Theatre).',
      'The Graveyard shows only the Church road; no road to the Laboratory was found.',
    },
  },

  -- Heroes: actions per turn, starting place and special action (rulebook badges; Courier and Mayor starts from the mod).
  heroes = {
    archaeologist = {actions=4, start='Docks', special='pickup-adjacent'},
    courier = {actions=4, start='Shop', special='join-hero', notSolo=true},
    explorer = {actions=3, start='Camp', special='go-anywhere'},
    inspector = {actions=4, start='Precinct', special='go-to-monster'},
    mayor = {actions=5, start='Theatre'},
    professor = {actions=4, start='Hospital', special='nudge'},
    scientist = {actions=4, start='Institute', passive='plus-one'},
    how = 'rulebook badges and the mod\'s hero spots', sure = 'high',
  },

  -- Villagers' safe places (written on their movers; the profile has the same from the mod).
  villagers = {
    ['Dr. Cranley']='Precinct', ['Dr. Reed']='Camp', Elizabeth='Tower', Fritz='Institute', Lucy='Mansion',
    Maleva='Shop', Maria='Camp', ['Prof. Pearson']='Museum', Renfield='Hospital', ['Wilbur & Chick']='Dungeon',
  },

  -- Each Monster's Frenzy Order, starting place and task pieces (from the mats, the mat back and the rulebook).
  monsters = {
    dracula = {order=1, start='Crypt', coffins={'Crypt','Dungeon','Graveyard','Cave'}, how='mat back and Dracula mat', sure='high'},
    mummy = {order=2, start='Museum', how='mat back', sure='high'},
    frankenstein = {order=3, start='Graveyard', target=11, partner='bride', how='mat back and rulebook', sure='high'},
    bride = {order=3, start='Dungeon', target=8, partner='frankenstein', neverFrenzied=true, how='mat back and rulebook', sure='high'},
    creature = {order=4, start='Lagoon', water=true, how='mat back', sure='high'},
    wolfman = {order=5, start='Mansion', how='mat back', sure='high'},
    invisibleman = {order=6, start='Inn', how='mat back', sure='high'},
  },

  -- The Mummy's tablet: six numbered spots round a ring plus an empty centre spot. A scarab slides along a
  -- groove into an empty neighbouring spot. Setup: scarabs 1-3 go on spots 4-6 and scarabs 4-6 on spots 1-3, each
  -- trio in random order; the centre starts empty.
  tablet = {
    spots = {'1','2','3','4','5','6','centre'},
    grooves = {{'1','2'},{'2','3'},{'3','4'},{'4','5'},{'5','6'},{'6','1'},
      {'centre','1'},{'centre','2'},{'centre','3'},{'centre','4'},{'centre','5'},{'centre','6'}},
    how = 'Mummy mat (the channels between each pair of neighbouring spots also open onto the centre) and the rulebook example (the centre scarab slides straight to spot 2)', sure = 'medium',
    note = 'first read as the centre joined only to spots 2 and 5, which leaves most legal starts unsolvable (checked by test); with the centre joined to every spot each start takes 11 to 15 moves',
  },

  -- The Creature's boat path on his mat, from Start to the Lair (the last blue cross). Each Item moves the boat to
  -- the next cross of its colour further along; each Power moves it back one cross.
  boatPath = {'start','red','yellow','blue','red','blue','yellow','red','blue','yellow','blue','yellow','red','blue','red','yellow','blue','yellow','red','blue'},
  boatHow = 'Creature mat, following the channels between the islands and logs; 19 crosses (7 blue, 6 red, 6 yellow) all used once',
  boatSure = 'medium',

  -- The Wolf Man's mat: six empty spots, two each for strengths 1, 2 and 3. A blue Item fills an empty spot of its strength.
  cureSpots = {1,2,3,1,2,3}, cureHow = 'Wolf Man mat', cureSure = 'high',

  -- The Invisible Man's mat: one evidence spot for an Item from each of these places.
  evidence = {'Inn','Barn','Mansion','Laboratory','Institute'}, evidenceHow = 'Invisible Man mat and rulebook example', evidenceSure = 'high',

  -- Each of the three dice has six faces: three hits, two blanks and one Power. The mod names one hit face "HIt",
  -- so read face names without regard to case.
  dice = {hit=3, blank=2, power=1, how='the dice faces named in the save', sure='high'},

  terrorTrack = {skull=7, soloStart=3, how='board track (0 to 6, then the skull)', sure='high'},

  -- Monster card events, in Buddy's words. 'monster' is whose event it is (skip it if that Monster isn't in the game).
  events = {
    ['frenzy-and-walk'] = {text='The Frenzy marker passes on, then every Villager out on the board takes one step nearer home.'},
    ['villager'] = {text='A Villager turns up at a place (which one is in the card data).'},
    ['dracula-gaze'] = {monster='dracula', text='The person nearest Dracula, Hero or Villager, is drawn 3 spaces closer to him.'},
    ['dracula-sunrise'] = {monster='dracula', text='Dracula retreats to the Crypt.'},
    ['dracula-bat'] = {monster='dracula', text="Dracula appears beside the current player's Hero."},
    ['mummy-soul'] = {monster='mummy', text='The Soul sign goes to the current player if nobody has it yet; whoever holds it is drawn 3 spaces nearer the Mummy.'},
    ['frankenstein-meeting'] = {monster='frankenstein', text='The Bride heads 2 spaces nearer Frankenstein.'},
    ['creature-retreat'] = {monster='creature', text='The Creature dives back to a water space (which one is in the card data).'},
    ['wolfman-hunt'] = {monster='wolfman', text='The Hunted emblem goes to the current player if nobody has it yet; the Wolf Man then closes 3 spaces on whoever holds it.'},
    ['invisibleman-thief'] = {monster='invisibleman', text='The Invisible Man turns up wherever the most Items lie and clears them all into the discard.'},
  },

  -- The 30 Monster cards by the mod's card ID: Items to draw, the event, then the strike (Monsters left to right,
  -- 'frenzy' = the Frenzied Monster), spaces moved and dice rolled. All read from the card sheet image.
  -- Symbols: purple claw Creature, crescent and head Wolf Man, blue hat Invisible Man, red bat Dracula,
  -- jackal head Mummy, outlined head with bolts Frankenstein, solid green hair Bride (the rulebook's
  -- "Innocent" example fixes which green symbol is which).
  monsterCardsHow = 'card sheet image (deck 80e705, sheet 108, 10 by 4)', monsterCardsSure = 'high',
  monsterCards = {
    [10800] = {items=3, event='frenzy-and-walk', strike={'frenzy'}, move=3, dice=2},
    [10801] = {items=2, event='frankenstein-meeting', strike={'creature','wolfman','invisibleman'}, move=2, dice=1},
    [10802] = {items=2, event='wolfman-hunt', strike={'creature','dracula','frenzy'}, move=1, dice=2},
    [10803] = {items=0, event='creature-retreat', place='Lagoon', strike={'wolfman','bride','frenzy'}, move=1, dice=3},
    [10804] = {items=2, event='wolfman-hunt', strike={'creature','dracula','frenzy'}, move=1, dice=2},
    [10805] = {items=3, event='frenzy-and-walk', strike={'frenzy'}, move=3, dice=2},
    [10806] = {items=2, event='frankenstein-meeting', strike={'creature','wolfman','invisibleman'}, move=2, dice=1},
    [10807] = {items=2, event='invisibleman-thief', strike={'mummy','creature','frankenstein'}, move=1, dice=3},
    [10808] = {items=3, event='villager', villager='Maria', place='Barn', strike={'frankenstein','bride','frenzy'}, move=1, dice=3},
    [10809] = {items=3, event='villager', villager='Renfield', place='Docks', strike={'dracula','frenzy'}, move=2, dice=2},
    [10810] = {items=3, event='villager', villager='Elizabeth', place='Mansion', strike={'frankenstein','bride','frenzy'}, move=1, dice=2},
    [10811] = {items=3, event='villager', villager='Lucy', place='Theatre', strike={'dracula','frenzy'}, move=2, dice=1},
    [10812] = {items=3, event='villager', villager='Wilbur & Chick', place='Shop', strike={'frankenstein','bride','frenzy'}, move=1, dice=3},
    [10813] = {items=3, event='villager', villager='Maleva', place='Camp', strike={'wolfman','frenzy'}, move=1, dice=2},
    [10814] = {items=3, event='villager', villager='Fritz', place='Tower', strike={'frankenstein','bride','frenzy'}, move=1, dice=2},
    [10815] = {items=0, event='mummy-soul', strike={'wolfman','dracula','invisibleman'}, move=1, dice=2},
    [10816] = {items=2, event='dracula-gaze', strike={'mummy','invisibleman','creature'}, move=1, dice=2},
    [10817] = {items=0, event='dracula-sunrise', strike={'invisibleman','frankenstein','frenzy'}, move=1, dice=2},
    [10818] = {items=2, event='invisibleman-thief', strike={'mummy','creature','frankenstein'}, move=1, dice=3},
    [10819] = {items=0, event='mummy-soul', strike={'wolfman','dracula','invisibleman'}, move=1, dice=2},
    [10820] = {items=2, event='invisibleman-thief', strike={'mummy','creature','frankenstein'}, move=1, dice=3},
    [10821] = {items=2, event='frankenstein-meeting', strike={'creature','wolfman','invisibleman'}, move=2, dice=1},
    [10822] = {items=3, event='villager', villager='Prof. Pearson', place='Cave', strike={'mummy','frenzy'}, move=2, dice=2},
    [10823] = {items=3, event='villager', villager='Dr. Cranley', place='Laboratory', strike={'invisibleman','frenzy'}, move=1, dice=2},
    [10824] = {items=0, event='mummy-soul', strike={'wolfman','dracula','invisibleman'}, move=1, dice=2},
    [10825] = {items=2, event='dracula-bat', strike={'mummy','bride','invisibleman'}, move=1, dice=2},
    [10826] = {items=2, event='wolfman-hunt', strike={'creature','dracula','frenzy'}, move=1, dice=2},
    [10827] = {items=0, event='creature-retreat', place='River', strike={'wolfman','bride','frenzy'}, move=1, dice=3},
    [10828] = {items=0, event='creature-retreat', place='Waterfront', strike={'wolfman','bride','frenzy'}, move=1, dice=3},
    [10829] = {items=3, event='villager', villager='Dr. Reed', place='Institute', strike={'creature','frenzy'}, move=1, dice=2},
  },

  -- The 20 Perk cards by the mod's card ID. Any player may play one during any Hero Phase; it costs no action.
  perksHow = 'card sheet image (deck 7dd5b9, sheet 109, 10 by 3)', perksSure = 'high',
  perks = {
    dawn = {text='No Monster Phase next time; 2 Items come out of the bag now.'},
    night = {text='Two more actions for whoever\'s turn it is.'},
    taxi = {text='A Hero of your choice jumps to any land space.'},
    rush = {text='One Hero walks up to 4 spaces.'},
    hurry = {text='Every Hero may walk up to 2 spaces.'},
    overstock = {text='One Item per player comes out of the bag.'},
    delivery = {text='One Hero passes any of their Items to another Hero anywhere on the board.', needsTwo=true},
    gather = {text='Heroes may all jump to one Hero\'s space.', needsTwo=true},
    repel = {text='Every Monster may be pushed up to 2 spaces.'},
    ['place-invisibleman'] = {monster='invisibleman', text='The Invisible Man jumps to a space you pick, or one Monster you pick is moved 3 spaces.'},
    ['place-dracula'] = {monster='dracula', text='Dracula jumps to a space you pick, or one Monster you pick is moved 3 spaces.'},
    ['place-frankenstein'] = {monster='frankenstein', alsoBride=true, text='Frankenstein or the Bride jumps to a space you pick, or one Monster you pick is moved 3 spaces.'},
    ['place-wolfman'] = {monster='wolfman', text='The Wolf Man jumps to a space you pick, or one Monster you pick is moved 3 spaces.'},
    ['place-mummy'] = {monster='mummy', text='The Mummy jumps to a space you pick, or one Monster you pick is moved 3 spaces.'},
    ['place-creature'] = {monster='creature', text='The Creature jumps to a space you pick (water too), or one Monster you pick is moved 3 spaces.'},
  },
  perkCards = {
    [10900]='dawn', [10901]='night', [10902]='place-invisibleman', [10903]='taxi', [10904]='place-dracula',
    [10905]='rush', [10906]='taxi', [10907]='place-frankenstein', [10908]='overstock', [10909]='delivery',
    [10910]='hurry', [10911]='gather', [10912]='overstock', [10913]='dawn', [10914]='night',
    [10915]='place-wolfman', [10916]='place-mummy', [10917]='place-creature', [10918]='repel', [10919]='rush',
  },
  perkSoloHow = 'reasoned: these two do nothing with one Hero, matching the rulebook\'s note that two Perks are redrawn in a solo game',
  perkSoloSure = 'medium',

  -- Item colour and strength, where seen. The 60 token images were never cached (the bag was not opened), so the
  -- other 29 kinds are unknown until the tokens are seen in a live game.
  items = {
    Torch = {colour='red', strength=5}, Pitchfork = {colour='red', strength=4}, ['Bear Trap'] = {colour='red', strength=4},
    Knife = {colour='red', strength=3}, Kite = {colour='blue', strength=1}, Experiment = {colour='blue', strength=2},
    Crucifix = {colour='yellow', strength=4}, Garlic = {colour='yellow', strength=2}, Flower = {colour='yellow', strength=2},
    Searchlight = {colour='blue', strength=2, sure='low', note='colour from a small setup picture; the Precinct item there is blue'},
  },
  itemsHow = 'rulebook pictures and examples', itemsSure = 'high',
}

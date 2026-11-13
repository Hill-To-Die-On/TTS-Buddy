-- Captured, the Core campaign's forced mission (played straight after losing Incoming or Drawn In), in Buddy's mission
-- format (missions/FORMAT.md). Drafted on 12 November 2026 from the mission entry in The User's copy of the Core
-- Campaign Guide (page 5); the FAQ corrects nothing here. In our own words: numbers, ids and squares only, no wording
-- from the book. Squares are on the mission's grid, maps/captured.lua.
--
-- Two phases: first each hero gets to the equipment cache in the Hallway to turn their items face up; once every hero
-- has, the Escape event switches on the passageway rules (they are printed under it), and the heroes must open the
-- yellow passageways in the Trash Compactor and reach them.
IAMissions = IAMissions or {}
IAMissions.captured = {
  id = 'captured', name = 'Captured', campaign = 'core', kind = 'forced mission',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide page 5 (The User\'s copy), read 12 November 2026',

  map = {
    grid = 'captured',
    areas = {'hallway', 'trash-compactor', 'storage-room'},
    objects = {
      {id='terminal-yellow-1', kind='terminal', colour='yellow', at='3,3'},
      {id='terminal-yellow-2', kind='terminal', colour='yellow', at='3,11'},
      {id='terminal-red', kind='terminal', colour='red', at='13,12'},
      {id='hallway-door', kind='door', at={'7,2 E', '7,3 E'}, locked='all'},
      {id='compactor-door', kind='door', at={'6,7 E', '6,8 E'}},
      {id='cell-door', kind='door', at={'14,7 E', '14,8 E'}},
      {id='storage-door', kind='door', at={'6,13 E', '6,14 E'}, locked='all'},
    },
    points = {
      {id='entrance', kind='entrance', at='16,8'},   -- the heroes' cell
      {id='green-nw', kind='deployment', colour='green', at='5,2'},
      {id='green-sw', kind='deployment', colour='green', at='5,13'},
      {id='green-se', kind='deployment', colour='green', at='16,13'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- a forced mission uses the threat level of the mission before it; 2 is the default for testing
    heroes = 'entrance',   -- the map's blue Rebel token in the cell; the entry names no other start
    initial = {'officer', 'officerElite', 'stormtrooper', 'stormtrooperElite'},
    reserved = {},
    open = 3,
    allies = {allowed=false},
    positions = {
      officer = {'14,2'},
      stormtrooper = {'12,2', '14,5', '14,10'},
      officerElite = {'13,13'},
      stormtrooperElite = {'8,13', '10,13', '8,15'},
    },
  },

  -- One for each hero (IAMission.new(m, {heroes=n})); it counts down as each hero turns their items face up.
  counters = {itemsFaceDown = {heroes=1}},

  tokens = {
    {id='equipment', kind='mission', colour='neutral', side='neutral', at='9,2'},  -- the equipment cache
    -- Imperial side up: closed passageways. Turned to the Rebel side: open passageways.
    {id='red-hallway', kind='passage', colour='red', side='imperial', at='10,3'},
    {id='red-storage', kind='passage', colour='red', side='imperial', at='10,12'},
    {id='yellow-1', kind='passage', colour='yellow', side='imperial', at='12,7'},
    {id='yellow-2', kind='passage', colour='yellow', side='imperial', at='12,8'},
  },

  rules = {
    {id='items-face-down', kind='interact', target='equipment', by='hero',
      text='Every hero\'s Item cards start face down and cannot be used. A hero may interact with the equipment cache to turn their own items face up.'},
    {id='incapacitated', kind='incapacitate', who='hero', actions=1, only='move',
      text='A hero who withdraws is incapacitated instead: when activating they get 1 action, and it can only be a move.'},
    {id='unarmed', text='A hero without a weapon may attack an adjacent hostile figure with 1 green and 1 yellow die. First they test Strength; on a pass the attack gains a surge for 2 more damage.'},
    {id='doors-locked', kind='locked', doors={'hallway-door', 'storage-door'}, to='all',
      allow={['hallway-door']=false, ['storage-door']=false},
      text='The Storage Room and Hallway doors are locked.'},
    {id='doors-open-to-imperials', kind='doorNoBlock', side='imperial',
      text='A door next to an Imperial figure does not block that figure\'s movement or line of sight.'},
    -- Printed under the Escape event, so they hold once it has fired.
    {id='terminals', kind='interact', target='terminal', by='hero', active=false,
      test={attributes={'insight', 'tech'}, choose=true, successes=1},
      text='A hero may interact with a terminal (Insight or Tech test) to turn every Imperial mission token of that terminal\'s colour to its Rebel side.'},
    {id='teleport', kind='interact', target='red open passageway', by='any', active=false,
      effects={{kind='place', figure='self', to={area='trash-compactor'}}},
      text='Any figure may interact with a red Rebel mission token to place itself in any empty space of the Trash Compactor.'},
    {id='depart', active=false,
      text='When every hero is on or next to a yellow Rebel mission token, they depart and the mission ends.'},
  },

  events = {
    {id='items-recovered', when={on='interacted', match={target='equipment'}}, repeating=true,
      text='A hero turns their items face up.',
      effects={{kind='addCounter', counter='itemsFaceDown', by=-1}}},
    {id='escape', when={state={counter='itemsFaceDown', atMost=0}},
      text='Every hero has their items back: their rescuer urges them to hack the system and open the passages.',
      effects={{kind='enableRule', rule='terminals'}, {kind='enableRule', rule='teleport'}, {kind='enableRule', rule='depart'}, {kind='revealEnding', ending='departed'}}},
    {id='red-passages', when={on='interacted', match={target='terminal-red', result='pass'}, ['if']={fired='escape'}},
      text='The red terminal is hacked: the red passageways open.',
      effects={{kind='flipTokens', colour='red', side='imperial', to='rebel'}}},
    {id='yellow-passages', when={on='interacted', match={target={'terminal-yellow-1', 'terminal-yellow-2'}, result='pass'}, ['if']={fired='escape'}},
      text='A yellow terminal is hacked: the yellow passageways open.',
      effects={{kind='flipTokens', colour='yellow', side='imperial', to='rebel'}}},
    {id='doors-open', when={state={tokenSide='yellow-1', side='rebel'}},
      text='With the yellow passageways open, every door opens.',
      effects={{kind='unlockDoor', door='hallway-door'}, {kind='unlockDoor', door='storage-door'}, {kind='openAllDoors'}}},
  },

  endings = {
    {id='departed', hidden=true, winner='rebel',
      when={on='heroesAt', match={kind='passage', colour='yellow'}, ['if']={all={{fired='escape'}, {tokenSide='yellow-1', side='rebel'}}}},
      text='Every hero is on or next to a yellow Rebel token: they depart and the Rebels win.',
      effects={}},
    {id='recaptured', winner='imperial', when={on='heroesWounded'},
      text='Every hero is wounded: the Empire wins.',
      -- The 2 influence is printed straight after this outcome's box, with no Additional Rewards heading (sure: medium).
      effects={{kind='influence', amount=2}}},
  },

  rewards = {},   -- the entry prints no additional rewards

  story = {
    intro = 'Held in an Imperial facility, the heroes hear their cell door is about to open and their gear is just down the hall.',
    rebelWin = 'Down the garbage chutes and out with other freed prisoners, the heroes reach a waiting transport.',
    imperialWin = 'Recaptured and shipped to a harsher prison, the heroes wait weeks before a Rebel strike frees them.',
  },
}

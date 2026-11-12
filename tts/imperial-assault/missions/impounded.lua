-- Impounded, an agenda mission of the Core campaign (agenda set Agents of the Empire), in Buddy's mission format
-- (missions/FORMAT.md). Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign
-- Guide (page 22) and the agenda card in the Workshop mod's deck. In our own words: numbers, ids and squares only, no
-- wording from the book or the card. Squares are on the mission's grid, maps/impounded.lua.
IAMissions = IAMissions or {}

IAMissions.impounded = {
  id = 'impounded', name = 'Impounded', campaign = 'core', kind = 'agenda mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 22 (The User\'s copy), read 12 November 2026; agenda card from the mod\'s deck',

  -- The agenda card that brings this mission in. The Imperial player buys it during the agenda step; the campaign
  -- session owns buying it. The card says it is played as a forced mission, straight away, not added to the active
  -- side missions (see the note in the report and project_memory/operations/contradictions.md).
  agenda = {set='Agents of the Empire', influence=4, play='forced', reward='Special Operations',
    text='Bought for 4 influence. The heroes must play this mission next; if the Empire wins, it takes the Special Operations reward card.'},

  map = {
    grid = 'impounded',
    objects = {
      {id='clamp-controls', kind='terminal', at='1,5'},
      {id='office-door', kind='door', at={'8,3 E', '8,4 E'}},
      {id='yard-door', kind='door', at={'10,5 S', '11,5 S'}},
      {id='pen-door', kind='door', at={'15,8 S', '16,8 S'}},
      {id='crate-1', kind='crate', at='7,2'}, {id='crate-2', kind='crate', at='10,8'},
    },
    points = {
      {id='entrance', kind='entrance', at='16,1'},
      {id='green-west', kind='deployment', colour='green', at='4,13'},
      {id='green-east', kind='deployment', colour='green', at='16,11'},
      {id='blue', kind='deployment', colour='blue', at='10,14'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- a default for tests; in a campaign the log's current threat level is used
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    initial = {'officerElite', 'nexu', 'nexuElite', 'royalGuard'},
    reserved = {},
    open = 3,
    -- The guide draws each Nexu as a round portrait centred on the corner of four squares (checked on the scan on 12
    -- November 2026): the Elite Nexu's on 16,5, 17,5, 16,6 and 17,6, the Nexu's on 14,7, 15,7, 14,8 and 15,8. Which two
    -- of the four a base takes is a choice the map doesn't settle; both lie east to west, as the tactics engine stands a
    -- Nexu, on the north pair, anchored at the west square. The Elite Nexu can't lie east to west from 17,5: the map
    -- ends at column 17.
    positions = {
      officerElite = {'2,5'},
      royalGuard = {'4,3', '4,5'},
      nexu = {'14,7'},
      nexuElite = {'16,5'},
    },
    special = 'Set one green neutral mission token aside: it becomes the hatch.',
  },

  flags = {clamps=false, pilot=false},

  tokens = {
    {id='pilot', kind='objective', colour='green', side='rebel', at='17,8'},
    {id='hatch', kind='objective', colour='green', side='neutral'},  -- off the map until Prep for Takeoff
  },

  rules = {
    {id='clamps', kind='interact', target='clamp-controls', by='hero', test={attributes={'tech', 'insight'}, successes=1},
      text='The terminal is the docking clamp controls. A hero may interact with it, testing Tech or Insight, to release the clamps; the terminal is then discarded.'},
    {id='pilot', kind='carry', tokens={'pilot'}, by='hero', penalty={speed=-1, block=-1},
      text='The Rebel mission token is the pilot. A hero may pick the pilot up; while carrying him the hero has 1 less Speed and 1 less block on defence.'},
    {id='hatch', kind='interact', target='hatch', by='hero', carrying='pilot', active=false,
      text='Once the hatch is placed, a hero carrying the pilot may interact with it so the pilot departs.'},
  },

  events = {
    {id='clamps-released', when={on='interacted', match={target='clamp-controls', result='pass'}},
      text='A hero releases the docking clamps.',
      effects={{kind='removeToken', token='clamp-controls'}, {kind='setFlag', flag='clamps'}}},
    {id='pilot-retrieved', when={on='tokenTaken', match={token='pilot', side='rebel'}},
      text='A hero picks up the pilot.',
      effects={{kind='setFlag', flag='pilot'}}},
    {id='prep-for-takeoff', when={state={all={{flag='clamps'}, {flag='pilot'}}}},
      text='With the clamps released and the pilot in hand, the ship can leave, and the Empire rushes in.',
      effects={
        {kind='threat', amount={threatLevel=1}},
        {kind='optionalDeployment', text='The Imperial player resolves an optional deployment.'},
        {kind='placeToken', token='hatch', at='10,14', text='The green token goes on the blue point: it is the hatch.'},
        {kind='enableRule', rule='hatch'},
        {kind='revealEnding', ending='pilot-departs'}}},
  },

  endings = {
    {id='pilot-departs', hidden=true, winner='rebel', when={on='interacted', match={target='hatch'}},
      text='The pilot departs through the hatch: the Rebels win.',
      effects={}},  -- the guide prints no reward for this ending
    {id='grounded', winner='imperial', when={any={{on='endOfRound', round=5}, {on='heroesWounded'}}},
      text='Round 5 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='rewardCard', card='Special Operations', to='imperial'}}},
  },

  rewards = {},  -- the guide prints no additional rewards for this mission

  story = {
    intro = 'An Imperial garrison has clamped a ship and its pilot down. The heroes must release the clamps and get the pilot aboard before the garrison closes in.',
    rebelWin = 'The pilot is aboard and the ship lifts off.',
    imperialWin = 'The ship stays clamped and its crew falls into Imperial hands.',
  },
}

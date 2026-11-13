-- A New Threat, the Core campaign's first story mission after a Rebel win in Aftermath, in Buddy's mission format
-- (missions/FORMAT.md). Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign
-- Guide (pages 24 and 25); the FAQ corrects nothing here. In our own words: numbers, ids and squares only, no wording
-- from the book. Squares are on the mission's grid, maps/a-new-threat.lua.
IAMissions = IAMissions or {}
IAMissions['a-new-threat'] = {
  id = 'a-new-threat', name = 'A New Threat', campaign = 'core', kind = 'story mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide pages 24 and 25 (The User\'s copy), read 12 November 2026',

  map = {
    grid = 'a-new-threat',
    areas = {'north-building', 'east-room', 'south-building'},
    objects = {
      {id='terminal-1', kind='terminal', at='2,6'},   -- one face-down coloured terminal token goes on each
      {id='terminal-2', kind='terminal', at='15,8'},
      {id='terminal-3', kind='terminal', at='11,18'},
      {id='north-door', kind='door', at={'7,4 E', '7,5 E'}, leadsTo='north-building'},
      {id='east-door', kind='door', at={'14,9 S', '15,9 S'}, leadsTo='east-room'},
      {id='south-door', kind='door', at={'7,17 E', '7,18 E'}, leadsTo='south-building'},
      {id='crate-1', kind='crate', at='4,3'}, {id='crate-2', kind='crate', at='7,6'},
      {id='crate-3', kind='crate', at='15,14'}, {id='crate-4', kind='crate', at='10,17'},
    },
    points = {
      {id='entrance', kind='entrance', at='6,8'},
      {id='green-ne', kind='deployment', colour='green', at='11,4'},
      {id='green-south', kind='deployment', colour='green', at='11,15'},
      {id='green-sw', kind='deployment', colour='green', at='2,16'},
      {id='yellow', kind='deployment', colour='yellow', at='2,8', active=false}, -- Weiss arrives here; not a normal point
    },
  },

  setup = {
    threat = 0, round = 1, threatLevel = 2, -- the campaign log gives 3 for a story mission; 2 is the default for testing
    heroes = 'entrance',
    initial = {'nexuElite', 'probeDroid', 'probeDroid', 'probeDroidElite'},
    reserved = {'weiss', 'nexu'},
    open = 2,
    positions = {
      probeDroidElite = {'8,4'},   -- by the north door
      probeDroid = {{'13,12'}, {'10,14'}},   -- the two regular Probe Droid groups
      nexuElite = {'4,16'},        -- its large token covers 4,16 to 5,17
    },
    -- Special setup: one red, one blue and one green terminal token go face down, one on each terminal space, in an
    -- order the placing player chooses (dealt here as hidden colours on the three terminals, shuffled).
    deal = {{tokens={'terminal-1', 'terminal-2', 'terminal-3'}, colours={'red', 'blue', 'green'}, random=true}},
  },

  counters = {investigated = 0},

  -- The coloured terminal tokens: each lies face down on one of terminal-1 to terminal-3 until a hero interacts with it.
  tokens = {
    {id='terminal-red', kind='terminal-token', colour='red', side='neutral', facedown=true},
    {id='terminal-blue', kind='terminal-token', colour='blue', side='neutral', facedown=true},
    {id='terminal-green', kind='terminal-token', colour='green', side='neutral', facedown=true},
  },

  rules = {
    {id='doors-locked', kind='locked', doors='all', to='rebel',
      text='Doors are locked to Rebel figures.'},
    {id='attack-doors', kind='attackable', target='door', by='rebel', health=5, defence={'black'},
      text='A Rebel figure may attack a door: 5 health, one black defence die.'},
    {id='investigate', kind='interact', target='terminal', by='hero',
      test={byColour={red={attributes={'strength'}, successes=2}, blue={attributes={'insight'}, successes=2},
        green={attributes={'tech'}, successes=2}}},
      text='A hero may interact with a terminal: turn its token colour side up and test by colour (red: 2 Strength, blue: 2 Insight, green: 2 Tech). On a pass that terminal is investigated.'},
  },

  events = {
    {id='arrival', when={on='endOfRound', round=5},
      text='At the end of round 5 General Weiss arrives in his walker.',
      effects={{kind='deploy', group='weiss', to={point='yellow'}, text='The reserved General Weiss deploys at the yellow point.'}}},
    {id='defence-protocols', when={on='doorOpened'}, repeating=true,
      text='Each time a door opens, the Imperial player picks one response; each response may be picked only once.',
      effects={
        {kind='choose', by='imperial', once=true, options={
          {id='stun', text='Each hero within 3 spaces of the opened door tests Insight; each who fails is Stunned.',
            effects={{kind='test', attributes={'insight'}, who='each hero within 3 spaces of the opened door',
              fail={{kind='condition', condition='stunned', target='that hero'}}}}},
          {id='threat', text='The Imperial player gains 6 threat.',
            effects={{kind='threat', amount=6}}},
          {id='probe-droids', text='Each Probe Droid may make 1 move and 1 attack.',
            effects={{kind='interrupt', actions={'move', 'attack'}, figure='each Probe Droid'}}},
          -- near={fact='door'}: the door the fact that fired this event names (the one that just opened).
          {id='nexu', text='The reserved Nexu is placed on an interior space within 3 spaces of the opened door.',
            effects={{kind='deploy', group='nexu', to={near={fact='door'}, within=3, interior=true}}}},
        }},
      }},
    {id='revelation-red', when={on='interacted', match={kind='terminal', colour='red', result='pass'}},
      text='The red terminal is investigated: its data points to Weiss and his research into new war machines.',
      effects={{kind='revealToken', token='terminal-red'}, {kind='addCounter', counter='investigated', by=1}}},
    {id='revelation-blue', when={on='interacted', match={kind='terminal', colour='blue', result='pass'}},
      text='The blue terminal is investigated: shipment logs hint at a vehicle unlike anything the Empire fields.',
      effects={{kind='revealToken', token='terminal-blue'}, {kind='addCounter', counter='investigated', by=1}}},
    {id='revelation-green', when={on='interacted', match={kind='terminal', colour='green', result='pass'}},
      text='The green terminal is investigated: one weapon project stands out among the prototypes.',
      effects={{kind='revealToken', token='terminal-green'}, {kind='addCounter', counter='investigated', by=1}}},
  },

  endings = {
    {id='investigated', winner='rebel', when={state={counter='investigated', atLeast=3}},
      text='Every terminal is investigated: the Rebels win.',
      effects={{kind='missionCard', card='Imperial Hospitality'}, {kind='xp', heroes=1}}},
    {id='held', winner='imperial', when={any={{on='endOfRound', round=7}, {on='heroesWounded'}}},
      text='Round 7 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='missionCard', card='Fly Solo'}, {kind='xp', imperial=1}}},
  },

  -- Given whichever side wins. The speed bonus: every terminal investigated before the end of round 5 earns the
  -- heroes 100 credits each more; otherwise the Imperial player gains 1 influence more.
  rewards = {
    {kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1},
    {kind='credits', perHero=100, ['if']={all={{counter='investigated', atLeast=3}, {roundAtMost=5}}}},
    {kind='influence', amount=1, ['if']={['not']={all={{counter='investigated', atLeast=3}, {roundAtMost=5}}}}},
  },

  story = {
    intro = 'The heroes slip into a strange jungle outpost run by General Weiss while another team draws the garrison away.',
    rebelWin = 'The heroes get out with the data, which speaks of a dangerous new weapon project.',
    imperialWin = 'Pinned down, the heroes are pulled out by their pilot with only rumours of Weiss\'s new weapon.',
  },
}

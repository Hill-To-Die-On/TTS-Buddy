-- Aftermath, the Core Set campaign's introductory mission, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry printed in the Learn to Play guide (the mod's cached PDF), in our
-- own words: numbers and ids only, no wording from the book. The Campaign Guide itself is not in the mod.
-- Positions (where the initial groups, the entrance and the yellow and red points are) come with the map grid, which
-- waits for the tile models to be cached; until then map.objects and map.points are names only.
IAMissions = IAMissions or {}
IAMissions.aftermath = {
  id = 'aftermath', name = 'Aftermath', campaign = 'core', kind = 'introductory story mission',
  trust = 'drafted', sure = 'high for the rules, events and endings; positions wait for the grid',
  source = 'Learn to Play guide, introductory mission entry (mod cache), paraphrased 12 November 2026',

  map = {
    placement = 'aftermath', -- IAMapPlacement.aftermath: where the tiles and markers sit
    grid = nil,              -- maps/aftermath.lua, not written yet: the tile models are not cached
    areas = {'storage-room', 'atrium'},
    objects = {
      {id='terminal-blue', kind='terminal', marker='Blue Terminal'},
      {id='terminal-green', kind='terminal', marker='Green Terminal'},
      {id='terminal-red', kind='terminal', marker='Red Terminal'},
      {id='atrium-door', kind='door', marker='Door', leadsTo='atrium'},
      {id='crate-1', kind='crate'}, {id='crate-2', kind='crate'}, {id='crate-3', kind='crate'},
    },
    points = {
      {id='entrance', kind='entrance'},
      {id='yellow', kind='deployment', colour='yellow'},
      {id='red', kind='deployment', colour='red', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- the introductory mission's; later missions read it from the campaign log
    heroes = 'entrance',   -- each hero starts on the free square nearest the entrance
    initial = {'officer', 'probeDroid', 'stormtrooper'}, -- placed where the mission map shows them
    reserved = {'eweb', 'officer', 'stormtrooper'},       -- kept face down until an event brings them in
    open = 0,
  },

  rules = {
    {id='attack-terminals', by='rebel', target='terminal', health=4, defence={'black'}, blockNextToImperial=1,
      text='Rebel figures may attack the terminals: 4 health, one black defence die, and 1 more block while any Imperial figure is next to the terminal.'},
    {id='doors-locked', side='imperial',
      text='Imperial figures cannot open doors.'},
  },

  events = {
    {id='fortified', when={on='doorOpened', door='atrium-door'},
      text='The moment the Atrium door opens, the reserves arrive.',
      effects={
        {kind='deploy', group='eweb', to={point='yellow', choice='imperial'}, focused=true,
          text='The E-Web Engineer deploys at a yellow point of the Imperial player\'s choosing and is focused.'},
        {kind='deploy', group='stormtrooper', to={area='storage-room'}, text='The reserved Stormtroopers deploy in the Storage Room.'},
        {kind='deploy', group='officer', to={area='storage-room'}, text='The reserved Imperial Officer deploys in the Storage Room.'},
      }},
    {id='lockdown', when={on='endOfRound', sameRoundAs={on='doorOpened', door='atrium-door'}},
      text='At the end of the round in which the door opened, the Imperial player picks one response.',
      effects={
        {kind='choose', by='imperial', options={
          {id='tougher-terminals', text='Every terminal now has 7 health.',
            effects={{kind='setHealth', target='terminal', health=7}}},
          {id='reseal-door', text='The Atrium door shuts and locks; Rebels may attack it (8 health, one black die); the red deployment point opens.',
            effects={
              {kind='closeDoor', door='atrium-door', locked=true},
              {kind='attackable', target='atrium-door', by='rebel', health=8, defence={'black'}},
              {kind='activatePoint', point='red'},
            }},
        }},
      }},
  },

  endings = {
    {id='terminals-destroyed', winner='rebel', when={on='destroyed', all='terminal'},
      text='Every terminal is destroyed: the Rebels win.',
      effects={{kind='missionCard', card='A New Threat'}, {kind='credits', perHero=100}}},
    {id='outlasted', winner='imperial', when={any={{on='endOfRound', round=6}, {on='heroesWounded'}}},
      text='Round 6 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='missionCard', card='Under Siege'}, {kind='influence', amount=1}}},
  },

  -- Given whichever side wins (sure: medium; the entry lists them apart from the two outcomes).
  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'The heroes storm an Imperial outpost whose transmitters are broadcasting a signal. The garrison seems to expect them, and their pilot warns that reinforcements are on the way.',
    rebelWin = 'The transmitters go dark, the garrison scatters, and the heroes get away in their transport.',
    imperialWin = 'Troops close in from every side and the heroes have to run, leaving the Imperials free to regroup.',
  },
}

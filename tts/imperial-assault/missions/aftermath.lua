-- Aftermath, the Core Set campaign's introductory mission, in Buddy's mission format (missions/FORMAT.md).
-- Checked on 12 November 2026 against the mission entry in The User's copy of the Core Campaign Guide (page 4),
-- after a first draft from the Learn to Play guide, which prints the same entry. In our own words: numbers, ids and
-- squares only, no wording from the book. Squares are on the mission's grid, maps/aftermath.lua.
IAMissions = IAMissions or {}
IAMissions.aftermath = {
  id = 'aftermath', name = 'Aftermath', campaign = 'core', kind = 'introductory story mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 4 (The User\'s copy), checked 12 November 2026; first drafted from the Learn to Play',

  map = {
    grid = 'aftermath',      -- IAMap.maps.aftermath
    placement = 'aftermath', -- IAMapPlacement.aftermath: the mod's 3D model, which fits the grid offline (to be confirmed live)
    areas = {'storage-room', 'atrium'},
    objects = {
      {id='terminal-1', kind='terminal', at='7,2'},
      {id='terminal-2', kind='terminal', at='6,4'},
      {id='terminal-3', kind='terminal', at='3,7'},
      {id='terminal-4', kind='terminal', at='10,8'},
      {id='atrium-door', kind='door', at={'6,6 E', '6,7 E'}, leadsTo='atrium'},
      {id='crate-1', kind='crate', at='5,2'}, {id='crate-2', kind='crate', at='4,7'}, {id='crate-3', kind='crate', at='11,8'},
    },
    points = {
      {id='entrance', kind='entrance', at='3,1'},
      {id='green', kind='deployment', colour='green', at='2,7'},
      {id='yellow-1', kind='deployment', colour='yellow', at='1,1'},
      {id='yellow-2', kind='deployment', colour='yellow', at='12,7'},
      {id='red', kind='deployment', colour='red', at='4,3', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- the introductory mission's; later missions read it from the campaign log
    heroes = 'entrance',   -- each hero starts on the free square nearest the entrance
    initial = {'officer', 'probeDroid', 'stormtrooper'},
    reserved = {'eweb', 'officer', 'stormtrooper'},       -- kept face down until an event brings them in
    open = 0,
    positions = {          -- where the mission map shows the initial groups
      stormtrooper = {'2,4', '3,5', '1,6'},
      probeDroid = {'3,6'},
      officer = {'5,7'},
    },
  },

  rules = {
    {id='attack-terminals', by='rebel', target='terminal', health=4, defence={}, block=1, blockNextToImperial=1,
      text='Rebel figures may attack the terminals: 4 health and a defence of 1 block, with no defence die, and 1 more block while any Imperial figure is next to the terminal.'},
    {id='doors-locked', side='imperial', allow={['atrium-door']=false},
      text='Imperial figures cannot open doors.'},
  },

  events = {
    {id='fortified', when={on='doorOpened', door='atrium-door'},
      text='The first time the Atrium door opens, the reserves arrive.',
      effects={
        {kind='deploy', group='eweb', to={points={'yellow-1', 'yellow-2'}, choice='imperial'}, focused=true,
          text='The E-Web Engineer deploys at a yellow point of the Imperial player\'s choosing and is focused.'},
        {kind='deploy', group='stormtrooper', to={area='storage-room'}, text='The reserved Stormtroopers deploy in the Storage Room.'},
        {kind='deploy', group='officer', to={area='storage-room'}, text='The reserved Imperial Officer deploys in the Storage Room.'},
      }},
    {id='lockdown', when={on='endOfRound', sameRoundAs={on='doorOpened', door='atrium-door'}},
      text='At the end of the round in which the door first opened, the Imperial player picks one response.',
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

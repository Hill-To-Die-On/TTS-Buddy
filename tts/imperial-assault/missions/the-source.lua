-- The Source, a Core Set campaign story mission, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (pages 38 and 39).
-- The FAQ corrects nothing here. In our own words: numbers, ids and squares only, no wording from the book.
-- Squares are on the mission's grid, maps/the-source.lua.
--
-- The elite Imperial Officer in the Junk Shop starts captured: a neutral mission figure the Rebels lead about and use
-- to open doors and secure the terminal, and that the Imperial player may free when no healthy Rebel figure is
-- within 3 spaces of him. "The door to the Inspection Station" is inspection-door (from tile 20B into 19B); "the door
-- to the Security Station" is security-door, the Incinerator's south door, which leads down through tile 37B into the
-- Security Station. Two reserved Imperial Officer groups: Awaiting Departure deploys one, On Board the other.
IAMissions = IAMissions or {}
IAMissions['the-source'] = {
  id = 'the-source', name = 'The Source', campaign = 'core', kind = 'story mission',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide pages 38 and 39 (The User\'s copy); drafted 12 November 2026',

  map = {
    grid = 'the-source',   -- IAMap.maps['the-source']
    placement = nil,       -- the mod's table: the model fits offline (D3), no placement file yet
    areas = {'incinerator', 'inspection-station', 'security-station', 'junk-shop'},
    objects = {
      {id='terminal-1', kind='terminal', at='7,13'},
      {id='security-door', kind='door', at={'2,5 S', '3,5 S'}, locked='all', leadsTo='security-station'},
      {id='inspection-door', kind='door', at={'12,4 S', '13,4 S'}, locked='all', leadsTo='inspection-station'},
      {id='junk-door', kind='door', at={'12,10 S', '13,10 S'}, locked='all'},
      {id='crate-1', kind='crate', at='6,3'}, {id='crate-2', kind='crate', at='6,7'},
      {id='crate-3', kind='crate', at='10,7'}, {id='crate-4', kind='crate', at='9,14'},
    },
    points = {
      {id='entrance', kind='entrance', at='12,12'},
      {id='green', kind='deployment', colour='green', at='13,5'},
      {id='yellow', kind='deployment', colour='yellow', at='3,5', active=false},
      {id='red', kind='deployment', colour='red', at='1,13', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- for testing; in play it comes from the campaign log
    heroes = 'entrance',
    initial = {'officerElite', 'nexu', 'nexuElite', 'royalGuard'},
    reserved = {'officer', 'officer', 'stormtrooper', 'stormtrooperElite'},
    open = 2,
    positions = {
      officerElite = {'13,11'},  -- the captured officer, neutral (mission figure captured-officer)
      nexu = {'14,5'},           -- a 1 by 2 base (unconfirmed) from 14,5 to 15,5
      nexuElite = {'10,9'},      -- from 10,9 to 11,9
      royalGuard = {'13,7', '15,7'},
    },
  },

  figures = {
    {id='captured-officer', name='Captured officer', unit='officerElite', side='neutral',
      text='The elite Imperial Officer in the Junk Shop is a prisoner: a neutral figure.'},
  },

  rules = {
    {id='doors-locked', kind='locked', to='all', doors='all', allow={['security-door']=false, ['inspection-door']=false, ['junk-door']=false},
      text='Every door is locked, to both sides.'},
    {id='lead-officer', kind='interact', target='captured-officer', by='rebel',
      text='A Rebel figure may interact with the captured officer to do one of: the hero and the officer each move 2 spaces; open a door next to the officer; secure a terminal next to the officer.',
      options={
        {id='move', text='The hero and the officer each move 2 spaces.',
          effects={{kind='move', figure='captured-officer', spaces=2, by='rebel'}, {kind='move', figure='self', spaces=2}}},
        {id='open', text='Open a door next to the officer.', effects={{kind='openDoor', door={near='captured-officer'}}}},
        {id='secure', text='Secure a terminal next to the officer.', effects={{kind='secure', target='terminal', near='captured-officer', side='rebel'}}},
      }},
    {id='free-officer', kind='interact', target='captured-officer', by='imperial',
      unless={figures={side='rebel', healthy=true, near={target='captured-officer', spaces=3}}},
      text='While no healthy Rebel figure is within 3 spaces of the captured officer, an Imperial figure may interact with him to free him.'},
  },

  events = {
    {id='opportune-moment', repeating=true, when={on='endOfRound'},
      text='Opportune Moment: at the end of each round the Imperial player picks one option.',
      effects={
        {kind='choose', by='imperial', options={
          {id='nudge', text='Move the captured officer 1 space.',
            effects={{kind='move', figure='captured-officer', spaces=1}}},
          {id='order', text='Resolve the captured officer\'s Order, on an Imperial figure in his line of sight rather than within 2 spaces.',
            effects={{kind='instruction', text='Resolve the captured officer\'s Order ability, choosing an Imperial figure in his line of sight.'}}},
          {id='rally', text='Each Imperial figure in the captured officer\'s line of sight gains 2 movement points.',
            effects={{kind='instruction', text='Each Imperial figure in the captured officer\'s line of sight gains 2 movement points.'}}},
          {id='strike', text='Spend 1 threat: one Imperial figure performs 1 move and 1 attack.',
            effects={{kind='threat', amount=-1, text='The Imperial player spends 1 threat.'},
              {kind='interrupt', actions={'move', 'attack'}, figure='imperial', text='One Imperial figure performs 1 move and 1 attack.'}}},
        }},
      }},
    {id='awaiting-departure', when={on='doorOpened', door='inspection-door'},
      text='Awaiting Departure: the door to the Inspection Station opens.',
      effects={
        {kind='activatePoint', point='yellow'}, {kind='deactivatePoint', point='green'},
        {kind='deploy', group='stormtrooper', to={area='incinerator'}, text='Deploy the reserved Stormtrooper group to the Incinerator.'},
        {kind='deploy', group='officer', to={area='incinerator'}, text='Deploy a reserved Imperial Officer to the Incinerator.'},
      }},
    {id='on-board', when={on='doorOpened', door='security-door'},
      text='On Board: the door to the Security Station opens.',
      effects={
        {kind='activatePoint', point='red'}, {kind='deactivatePoint', point='yellow'},
        {kind='deploy', group='stormtrooperElite', to={area='security-station'}, text='Deploy the reserved elite Stormtrooper group to the Security Station.'},
        {kind='deploy', group='officer', to={near='terminal-1'}, text='Deploy the other reserved Imperial Officer to a space next to the terminal.'},
      }},
  },

  endings = {
    {id='terminal-secured', winner='rebel', when={on='secured', match={target='terminal-1'}},
      text='The terminal is secured: the Rebels win.',
      effects={
        {kind='missionCard', card='Last Stand'}, {kind='xp', heroes=1},
        {kind='credits', perHero=100, ['if']={roundAtMost=6}},   -- secured before the end of round 6
      }},
    {id='officer-freed', winner='imperial', when={on='interacted', match={target='captured-officer', side='imperial'}},
      text='The captured officer is freed: the Empire wins.',
      effects={
        {kind='missionCard', card='Desperate Hour'}, {kind='xp', imperial=1},
        {kind='influence', amount=1, ['if']={notFired='on-board'}},   -- freed before the Security Station door opened
      }},
    {id='held', winner='imperial', when={any={{on='endOfRound', round=8}, {on='heroesWounded'}}},
      text='Round 8 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='missionCard', card='Desperate Hour'}, {kind='xp', imperial=1}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Hunting the source of Weiss\'s supplies, the heroes seize an Imperial officer and march him through a locked-down plant towards its records.',
    rebelWin = 'The records show the weapon never existed: it was bait to draw out the Rebel fleet.',
    imperialWin = 'The officer breaks free and raises the alarm, and the heroes have to flee empty-handed.',
  },
}

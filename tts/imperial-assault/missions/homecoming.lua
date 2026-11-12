-- Homecoming, a green side mission of the Core Set campaign, in Buddy's mission format (missions/FORMAT.md). Read on
-- 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 13). The FAQ has no
-- correction for this mission. In our own words: numbers, ids and squares only, no wording from the book. Squares are
-- on the mission's grid, maps/homecoming.lua.
local DOORS = {'west-door', 'east-door', 'south-door'}

IAMissions = IAMissions or {}
IAMissions.homecoming = {
  id = 'homecoming', name = 'Homecoming', campaign = 'core', kind = 'side mission (green)', page = 13,
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 13 (The User\'s copy), read 12 November 2026; FAQ checked, no correction',

  map = {
    grid = 'homecoming', -- IAMap.maps.homecoming
    placement = nil,     -- no placement of the mod's model yet
    areas = {'garage', 't16'},
    objects = {
      {id='terminal-1', kind='terminal', at='4,13'},
      {id='west-door', kind='door', at={'3,7 E', '3,8 E'}, leadsTo='garage', locked='all'},
      {id='east-door', kind='door', at={'9,7 E', '9,8 E'}, leadsTo='garage', locked='all'},
      {id='south-door', kind='door', at={'6,10 S', '7,10 S'}, leadsTo='garage', locked='all'},
      {id='crate-1', kind='crate', at='1,4'}, {id='crate-2', kind='crate', at='6,5'},
      {id='crate-3', kind='crate', at='11,9'}, {id='crate-4', kind='crate', at='6,13'},
    },
    points = {
      {id='entrance', kind='entrance', at='13,3'},
      {id='red', kind='deployment', colour='red', at='6,8'},
      {id='green-1', kind='deployment', colour='green', at='2,2'},
      {id='green-2', kind='deployment', colour='green', at='13,7'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,             -- a default for tests: in play it comes from the campaign log (IAMission.new opts.threatLevel)
    threatGain = {threatLevel=2}, optionalDeployment = true, -- every side mission
    heroes = 'entrance',
    initial = {'probeDroid', 'stormtrooper', 'trandoshan'},
    reserved = {'vader', 'stormtrooper'},
    open = 3,
    positions = {
      probeDroid = {'5,2'},                   -- the house
      trandoshan = {'9,1', '9,3'},            -- the strip east of the house
      stormtrooper = {'1,10', '3,10', '1,12'}, -- the south-west corner
    },
  },

  figures = {
    -- FORMAT GAP: setup has no place for a Rebel ally the mission provides; Luke's starting square is kept on his figure
    -- (at) and as the grid's 'luke-start' objective, and Buddy places him there after the heroes deploy.
    {id='luke', name='Luke Skywalker', unit='luke', side='rebel', at='10,4', mods={health={threatLevel=2}},
      text='Luke Skywalker (Hero of the Rebellion), controlled by the heroes for this mission, with extra health of twice the threat level.'},
  },

  rules = {
    {id='luke-ally', kind='ally', figure='luke', cost=0,
      text='The heroes control Luke Skywalker as an ally. He costs no threat and gives the Imperial player no optional deployment.'},
    {id='luke-health', kind='modify', figure='luke', mods={health={threatLevel=2}},
      text='Luke has extra health equal to twice the threat level.'},
    {id='doors-locked', kind='locked', to='all', doors='all',
      allow={['west-door']=false, ['east-door']=false, ['south-door']=false},
      text='Every door is locked to every figure.'},
    -- FORMAT GAP: the tactics state's allow table cannot keep the terminal to one figure; Buddy refuses any other
    -- figure's interaction with it, and the open-doors event matches only Luke's.
    {id='terminal', kind='interact', target='terminal-1', by='luke', actions=1,
      text='Luke may interact with the terminal to open every door at once. No other figure may use it.'},
    -- FORMAT GAP: no predicate counts the figures in an area, so the limit of two Imperial figures in the Garage is
    -- kept here (imperialAtMost) for Buddy to check on the table before Luke may interact with the T-16. Buddy reports
    -- the escape as an escaped fact for Luke.
    {id='t16-escape', kind='escape', via='t16', by='luke', imperialAtMost=2, active=false,
      text='Once the Garage is open, Luke may interact with the T-16 (its four blocked squares) to escape, if there are 2 or fewer Imperial figures in the Garage.'},
    {id='no-wounded-ending', text='Wounding every hero does not end this mission: it ends when Luke escapes or is defeated, or at the end of round 6.'},
  },

  events = {
    {id='open-doors', when={on='interacted', match={target='terminal-1', figure='luke'}},
      text='Luke works the terminal and every door opens.',
      effects={{kind='openAllDoors', text='Every door opens.'}}},
    -- Listed after open-doors, so the doors that event opens bring the Dark Lord in the same report.
    {id='the-dark-lord', when={any={
        {on='doorOpened', match={door=DOORS}},
        {state={any={{doorOpen='west-door'}, {doorOpen='east-door'}, {doorOpen='south-door'}}}},
      }},
      text='When the Garage doors open, Vader is waiting inside with troops, and the T-16 is ready to fly.',
      effects={
        {kind='deploy', group='vader', to={point='red'}, text='The reserved Darth Vader deploys at the red point.'},
        {kind='deploy', group='stormtrooper', to={area='garage'}, text='The reserved Stormtroopers deploy in the Garage.'},
        {kind='enableRule', rule='t16-escape', text='Luke may now escape in the T-16.'},
      }},
  },

  endings = {
    {id='luke-escapes', winner='rebel', when={on='escaped', match={named='luke'}, ['if']={fired='the-dark-lord'}},
      text='Luke escapes in the T-16: the Rebels win and earn Luke Skywalker as an ally.',
      effects={{kind='ally', ally='luke'}}},
    {id='luke-lost', winner='imperial', when={any={{on='endOfRound', round=6}, {on='defeated', match={named='luke'}}}},
      text='Round 6 ends, or Luke is defeated: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  -- Given whichever side wins.
  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Luke calls the heroes to his hideout on a farmstead crawling with Imperial troops. His ship is shut in the garage, and he needs a way in.',
    rebelWin = 'The T-16 lifts off through a storm of blaster fire, and Luke thanks the heroes for getting him out.',
    imperialWin = 'Heavy fire drives the heroes back and away from Luke, and they can only hope he gets clear on his own.',
  },
}

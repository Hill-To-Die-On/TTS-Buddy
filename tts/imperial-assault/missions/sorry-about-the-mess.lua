-- Sorry About the Mess, a green side mission of the Core Set campaign, in Buddy's mission format (missions/FORMAT.md).
-- Read on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 12). The FAQ has
-- no correction for this mission. In our own words: numbers, ids and squares only, no wording from the book. Squares
-- are on the mission's grid, maps/sorry-about-the-mess.lua.
IAMissions = IAMissions or {}
IAMissions['sorry-about-the-mess'] = {
  id = 'sorry-about-the-mess', name = 'Sorry About the Mess', campaign = 'core', kind = 'side mission (green)', page = 12,
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 12 (The User\'s copy), read 12 November 2026; FAQ checked, no correction',

  map = {
    grid = 'sorry-about-the-mess', -- IAMap.maps['sorry-about-the-mess']
    placement = nil,                -- no placement of the mod's model yet
    areas = {'garage'},
    objects = {
      {id='garage-door', kind='door', at={'4,7 S', '5,7 S'}, leadsTo='garage', locked='all'},
      {id='crate-1', kind='crate', at='2,2'}, {id='crate-2', kind='crate', at='11,7'},
      {id='crate-3', kind='crate', at='5,10'}, {id='crate-4', kind='crate', at='11,11'},
    },
    points = {
      {id='entrance', kind='entrance', at='15,6'},
      {id='red', kind='deployment', colour='red', at='1,4'},
      {id='yellow', kind='deployment', colour='yellow', at='4,4'},
      {id='green-1', kind='deployment', colour='green', at='4,10'},
      {id='green-2', kind='deployment', colour='green', at='14,10'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,             -- a default for tests: in play it comes from the campaign log (IAMission.new opts.threatLevel)
    threatGain = {threatLevel=2}, optionalDeployment = true, -- every side mission
    heroes = 'entrance',
    initial = {'probeDroidElite', 'stormtrooper'},
    reserved = {'eweb', 'officerElite', 'trandoshanElite'},
    open = 3,
    positions = {
      stormtrooper = {'9,4', '10,5', '10,6'}, -- the back room, north-west of the cantina
      probeDroidElite = {'12,9'},             -- the street
    },
  },

  figures = {
    -- FORMAT GAP: setup has no place for a Rebel ally the mission provides; Han's starting square is kept on his figure
    -- (at) and as the grid's 'han-start' objective, and Buddy places him there after the heroes deploy.
    {id='han', name='Han Solo', unit='han', side='rebel', at='16,5',
      text='Han Solo (Scoundrel), the elite card, controlled by the heroes for this mission.'},
    {id='gerrin', name='Gerrin', unit='officerElite', side='imperial', mods={health={threatLevel=2}},
      text='The reserved elite Imperial Officer, once Old Friends brings him in: extra health of twice the threat level.'},
  },

  rules = {
    {id='han-ally', kind='ally', figure='han', cost=0,
      text='The heroes control Han Solo as an ally. He costs no threat and gives the Imperial player no optional deployment.'},
    -- FORMAT GAP: the tactics state's allow table cannot let one figure through a locked door, so the door is locked to
    -- everyone there; when Han interacts with it, Buddy opens it and reports doorOpened.
    {id='garage-door-locked', kind='locked', to='all', doors={'garage-door'}, except='han', allow={['garage-door']=false},
      text='The Garage door is locked to every figure but Han Solo, who may open it as usual.'},
    {id='no-wounded-ending', text='Wounding every hero does not end this mission: it ends only when Gerrin or Han is defeated.'},
  },

  events = {
    {id='regulars', when={on='endOfRound', round=2},
      text='At the end of round 2, the Hunters arrive.',
      effects={
        {kind='deploy', group='trandoshanElite', to={entrance=true}, text='The reserved elite Trandoshan Hunters deploy at the entrance.'},
      }},
    {id='old-friends', when={on='doorOpened', door='garage-door'},
      text='When the Garage door opens, Gerrin is found inside.',
      effects={
        {kind='deploy', group='officerElite', named='gerrin', to={point='yellow'}, text='The reserved elite Imperial Officer, Gerrin, deploys at the yellow point.'},
        {kind='threat', amount={threatLevel=1}, text='The Imperial player gains threat equal to the threat level.'},
        {kind='optionalDeployment', at='red', text='The Imperial player may make an optional deployment at the red point.'},
        {kind='modify', figure='gerrin', mods={health={threatLevel=2}}, text='Gerrin gains health equal to twice the threat level.'},
        {kind='interrupt', figure='han', actions={'attack'}, target='gerrin', text='Han may interrupt to attack Gerrin.'},
        {kind='choose', by='imperial', text='Then the Imperial player picks one response.', options={
          {id='gerrin-strikes', text='Gerrin becomes focused and may interrupt to move once and attack once.',
            effects={
              {kind='condition', condition='focused', target='gerrin'},
              {kind='interrupt', figure='gerrin', actions={'move', 'attack'}},
            }},
          {id='eweb', text='The reserved E-Web Engineer deploys at the red point.',
            effects={{kind='deploy', group='eweb', to={point='red'}}}},
        }},
      }},
  },

  endings = {
    {id='gerrin-defeated', winner='rebel', when={on='defeated', match={named='gerrin'}},
      text='Gerrin is defeated: the Rebels win and earn Han Solo as an ally.',
      effects={{kind='ally', ally='han'}}},
    {id='han-defeated', winner='imperial', when={on='defeated', match={named='han'}},
      text='Han Solo is defeated: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  -- Given whichever side wins.
  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Han Solo meets the heroes outside a run-down garage where an Imperial officer is said to be busy. He has lifted a keycard and is keen to drop in.',
    rebelWin = 'The officer falls and Han, grinning, says he owes the heroes a favour and will repay it some day.',
    imperialWin = 'Blaster fire pins Han down and more troops pour in, so the heroes pull back before they are overrun.',
  },
}

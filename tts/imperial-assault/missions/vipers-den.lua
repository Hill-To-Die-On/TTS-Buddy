-- Viper's Den, a grey side mission of the Core campaign, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 16). In our
-- own words: numbers, ids and squares only, no wording from the book. Squares are on the mission's grid,
-- maps/vipers-den.lua.
IAMissions = IAMissions or {}
IAMissions['vipers-den'] = {
  id = 'vipers-den', name = 'Viper\'s Den', campaign = 'core', kind = 'side mission (grey)',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 16 (The User\'s copy), read 12 November 2026',

  map = {
    grid = 'vipers-den',
    objects = {
      {id='north-door', kind='door', at={'6,1 E', '6,2 E'}},
      {id='south-door', kind='door', at={'5,9 E', '5,10 E'}},
      {id='crate-1', kind='crate', at='4,1'}, {id='crate-2', kind='crate', at='2,6'},
      {id='crate-3', kind='crate', at='9,6'}, {id='crate-4', kind='crate', at='9,10'},
    },
    points = {
      {id='entrance', kind='entrance', at='15,9'},
      {id='green-north', kind='deployment', colour='green', at='9,1'},
      {id='green-east', kind='deployment', colour='green', at='13,7'},
      {id='green-south', kind='deployment', colour='green', at='8,10'},
      {id='yellow', kind='deployment', colour='yellow', at='1,9'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- a default for tests; in a campaign the log's current threat level is used
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    initial = {'eweb', 'stormtrooper', 'trandoshan'},
    reserved = {'officerElite', 'stormtrooper'},
    open = 3,
    positions = {
      eweb = {'8,3'},         -- the guide draws the E-Web as an oval over 8,3 and 8,4; it is a one-square figure
      stormtrooper = {'9,3', '10,5', '7,6'},
      trandoshan = {'7,9', '7,10'},
    },
  },

  tokens = {
    {id='memory-core', kind='objective', colour='red', side='imperial', at='4,5'},
  },

  rules = {
    {id='memory-core', kind='carry', tokens={'memory-core'}, by='any', dropOnDefeat=true,
      text='The Imperial mission token is a memory core in a wrecked droid. Any figure, of either side, may pick it up and carry it.'},
    {id='escape-with-core', kind='escape', via='entrance', by='any', carrying='memory-core',
      text='A figure carrying the memory core may leave the map through the entrance. No other figure may leave.'},
    {id='doors-locked', kind='locked', to='all', doors='all', allow={['north-door']=false, ['south-door']=false},
      text='The doors are locked to every figure.'},
    {id='attack-doors', kind='attackable', target='door', by='any', health=8, defence={},
      text='Any figure may attack a door: 8 health and no defence dice.'},
  },

  events = {
    {id='find-the-droid', when={on='doorOpened'},
      text='The first time any door opens, the reserves arrive at the yellow point.',
      effects={
        {kind='deploy', group='officerElite', to={point='yellow'}, text='The reserved elite Imperial Officer deploys at the yellow point.'},
        {kind='deploy', group='stormtrooper', to={point='yellow'}, text='The reserved Stormtroopers deploy at the yellow point.'},
      }},
  },

  -- Only the carrier of the memory core may leave the map (rule escape-with-core), so any escape is an escape with it.
  endings = {
    {id='core-recovered', winner='rebel', when={on='escaped', match={side='rebel'}},
      text='A Rebel figure leaves with the memory core: the Rebels win.',
      effects={{kind='rewardCard', card='Rebel Recon', to='rebel', choice='rebel',
        text='The Rebels choose one hero to take the Rebel Recon reward card.'}}},
    {id='core-taken', winner='imperial', when={any={{on='escaped', match={side='imperial'}}, {on='heroesWounded'}}},
      text='An Imperial figure leaves with the memory core, or every hero is wounded: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'A wrecked droid behind sealed doors holds a memory core, and both sides want it. Whoever gets it out first keeps what it knows.',
    rebelWin = 'The heroes slip out with the memory core.',
    imperialWin = 'The Empire carries off the memory core, or the heroes are cut down trying.',
  },
}

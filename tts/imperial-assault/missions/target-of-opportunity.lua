-- Target of Opportunity, a green side mission of the Core Set campaign, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 15), with the
-- reading notes in the library (TTS Buddy/mission-reads/target-of-opportunity.md). The FAQ has no correction for this
-- mission. Its errata to the Rebel Saboteur deployment cards belong to the unit data (the tactics session), and its
-- general ruling that a one-off deployment to a point does not make that point active is applied to the red point.
-- In our own words: numbers, ids and squares only, no wording from the book. Squares are on the mission's grid,
-- maps/target-of-opportunity.lua.
IAMissions = IAMissions or {}
local SABOTEURS = {'saboteur-1', 'saboteur-2'}

IAMissions['target-of-opportunity'] = {
  id = 'target-of-opportunity', name = 'Target of Opportunity', campaign = 'core', kind = 'side mission', deck = 'green', page = 15,
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide page 15 (The User\'s copy), read 12 November 2026; FAQ checked (no errata for this mission)',

  map = {
    grid = 'target-of-opportunity', -- IAMap.maps['target-of-opportunity']
    areas = {'cell', 'archive'},
    objects = {
      {id='terminal', kind='terminal', at='13,8'},
      {id='cell-door', kind='door', at={'3,10 E', '3,11 E'}, locked='all', leadsTo='cell'},
      {id='archive-door', kind='door', at={'8,9 S', '9,9 S'}, locked='all', leadsTo='archive'},
      {id='crate-1', kind='crate', at='10,2'}, {id='crate-2', kind='crate', at='1,7'},
      {id='crate-3', kind='crate', at='14,6'}, {id='crate-4', kind='crate', at='12,10'},
    },
    points = {
      {id='entrance', kind='entrance', at='8,3'},
      {id='green-1', kind='deployment', colour='green', at='3,7'},
      {id='green-2', kind='deployment', colour='green', at='12,5'},
      {id='red', kind='deployment', colour='red', at='8,13', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,        -- the first side mission slot's; Buddy passes the campaign's own (IAMission.new opts.threatLevel)
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    initial = {'officer', 'probeDroid', 'stormtrooper'},
    reserved = {'royalGuard'},
    open = 2,
    positions = {           -- where the mission map shows the initial groups
      stormtrooper = {'8,1', '7,5', '10,5'},
      officer = {'13,5'},
      probeDroid = {'13,6'},
    },
  },

  tokens = {
    {id='data-core', kind='data-core', colour='neutral', side='neutral', at='9,11'},
  },

  figures = {
    -- FORMAT GAP: a mission figure has no starting square in the format; `at` is ours, read from the map, unchecked.
    {id='saboteur-1', name='Rebel Saboteur', unit='rebelSaboteur', side='neutral', at='4,10',
      text='A captured saboteur in the Cell, neutral until the Cell door opens.'},
    {id='saboteur-2', name='Rebel Saboteur', unit='rebelSaboteur', side='neutral', at='4,11',
      text='A captured saboteur in the Cell, neutral until the Cell door opens.'},
  },

  rules = {
    {id='doors-locked', kind='locked', to='all', doors='all', allow={['cell-door']=false, ['archive-door']=false},
      text='Both doors are locked.'},
    {id='cell-terminal', kind='interact', target='terminal', by='hero', test={attributes={'tech'}, successes=2},
      unlocks='cell-door',
      text='A hero may interact with the terminal and needs 2 Tech successes to unlock the Cell door.'},
    -- FORMAT GAP: `defence` lists dice only; this door rolls none and has 5 block of its own. `block` is ours, unchecked.
    {id='archive-door-attackable', kind='attackable', target='archive-door', by='rebel', health=8, defence={}, block=5,
      text='A Rebel figure may attack the Archive door: 8 health, no defence dice, 5 block of its own.'},
    {id='saboteurs-neutral', figure=SABOTEURS,
      text='The two Rebel Saboteurs are neutral figures until the Cell door opens.'},
    {id='data-core-attackable', kind='attackable', target='data-core', by='rebel', health=6, defence={},
      text='A Rebel figure may attack the data core: 6 health, no defence.'},
    {id='saboteurs-ally', kind='ally', figure=SABOTEURS, cost=0, active=false,
      text='The heroes control the Rebel Saboteurs as allies and pay no threat for them.'},
    {id='saboteurs-incapacitated', kind='incapacitate', who=SABOTEURS, actions=1, active=false,
      text='A Saboteur who would be defeated is incapacitated instead, and takes only 1 action when activated.'},
    -- FORMAT GAP: no field for an attack bonus that holds only against one target and only while the attacker is not
    -- incapacitated; written as a modify rule with our own summary in `abilities`.
    {id='saboteurs-door-surge', kind='modify', figure=SABOTEURS, abilities={'+1 surge attacking the Archive door while not incapacitated'},
      active=false,
      text='While a Saboteur who is not incapacitated attacks the Archive door, add 1 surge to the results.'},
  },

  events = {
    {id='cell-unlocked', when={on='interacted', match={target='terminal', result='pass'}},
      text='A hero passes the terminal test: the Cell door is unlocked.',
      effects={{kind='unlockDoor', door='cell-door'}}},
    {id='finish-the-job', when={on='doorOpened', door='cell-door'},
      text='The Cell door opens: the Saboteurs join the heroes as allies.',
      effects={
        {kind='switchSide', figure='saboteur-1', to='rebel', controller='heroes'},
        {kind='switchSide', figure='saboteur-2', to='rebel', controller='heroes'},
        {kind='enableRule', rule='saboteurs-ally'},
        {kind='enableRule', rule='saboteurs-incapacitated'},
        {kind='enableRule', rule='saboteurs-door-surge'},
      }},
    {id='data-core-guards', when={on='doorOpened', door='archive-door'},
      text='The Archive door opens: the Royal Guards deploy at the red point, and the Imperial player may pay 2 threat to send them in at once.',
      effects={
        -- FAQ: a mission deploying to a point does not make it active, so the red point stays closed.
        {kind='deploy', group='royalGuard', to={point='red'}, text='The reserved Royal Guard group deploys at the red point.'},
        {kind='choose', by='imperial', text='Pay 2 threat?', options={
          {id='spend', text='Pay 2 threat: each Royal Guard interrupts to move once and attack once.',
            effects={{kind='threat', amount=-2}, {kind='interrupt', group='royalGuard', actions={'move', 'attack'}}}},
          {id='keep', text='Keep the threat.', effects={}},
        }},
      }},
  },

  endings = {
    {id='core-destroyed', winner='rebel', when={on='destroyed', object='data-core'},
      text='The data core is destroyed: the Rebels win.',
      effects={{kind='ally', ally='rebelSaboteur', text='The heroes gain the Rebel Saboteurs as allies.'}}},
    {id='held', winner='imperial', when={any={{on='endOfRound', round=6}, {on='heroesWounded'}}},
      text='Round 6 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  -- Given whichever side wins.
  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'A team of saboteurs went in without the heroes and were caught. Their cell is close to their target, an Imperial data core, so the heroes can free them, finish the job, or both.',
    rebelWin = 'The data core is wrecked and the heroes get out. The saboteurs send their thanks and offer their help in future.',
    imperialWin = 'Imperial troops close in, and the heroes pull out with the job unfinished.',
  },
}

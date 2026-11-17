-- Imperial Hospitality, a Core Set campaign story mission, in Buddy's mission format (missions/FORMAT.md).
-- Checked on 12 November 2026 against the mission entry in The User's copy of the Core Campaign Guide (pages 28 and
-- 29). The FAQ has no correction for this mission. In our own words: numbers, ids and squares only, no wording from
-- the book. Squares are on the mission's grid, maps/imperial-hospitality.lua.
IAMissions = IAMissions or {}
IAMissions['imperial-hospitality'] = {
  id = 'imperial-hospitality', name = 'Imperial Hospitality', campaign = 'core', kind = 'story mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide pages 28 and 29 (The User\'s copy), checked 12 November 2026',

  map = {
    grid = 'imperial-hospitality',
    areas = {'data-center', 'cell'},
    objects = {
      {id='terminal', kind='terminal', at='2,3'},
      {id='data-center-east', kind='door', at={'5,2 E', '5,3 E'}, leadsTo='data-center'},
      {id='data-center-south', kind='door', at={'3,4 S', '4,4 S'}, leadsTo='data-center'},
      {id='cell-door', kind='door', at={'11,6 E', '11,7 E'}, leadsTo='cell'},
      {id='crate-1', kind='crate', at='13,1'}, {id='crate-2', kind='crate', at='10,4'},
      {id='crate-3', kind='crate', at='3,6'}, {id='crate-4', kind='crate', at='6,13'},
    },
    points = {
      {id='entrance', kind='entrance', at='1,11'},
      {id='green-1', kind='deployment', colour='green', at='3,7'},
      {id='green-2', kind='deployment', colour='green', at='15,14'},
      {id='red-1', kind='deployment', colour='red', at='6,1', active=false},   -- active once Transmission Received
      {id='red-2', kind='deployment', colour='red', at='11,1', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- the default for testing; a campaign reads it from the log
    heroes = 'entrance',
    initial = {'probeDroid', 'probeDroid', 'royalGuard'},   -- two Probe Droid groups
    reserved = {'officer', 'trandoshan'},
    open = 2,
    positions = {          -- where the mission map shows the initial groups
      probeDroid = {{'6,8'}, {'12,12'}},
      royalGuard = {'12,8', '13,9'},
    },
  },

  tokens = {
    {id='captive', kind='mission', colour='blue', side='rebel', at='10,6'},   -- the captive, a neutral figure until the Cell opens
  },
  figures = {
    -- The captive has a stat line of his own and no Deployment card.
    {id='captive', name='The captive', side='neutral', stats={health=8, speed=2, defence={'white'}},
      text='A neutral figure until the Cell door opens, then a Rebel figure the heroes control as an ally: Health 8, Speed 2, one white defence die.'},
  },

  rules = {
    {id='doors-locked', kind='locked', to='all', doors='all',
      allow={['data-center-east']=false, ['data-center-south']=false, ['cell-door']=false},
      text='Every door is locked.'},
    {id='attack-doors', kind='attackable', target='door', by='rebel', health=6, defence={'black'},
      text='A Rebel figure may attack a door (6 health, one black defence die) to open it.'},
    {id='open-doors', kind='interact', target='door', by='rebel', test={attributes={'tech'}, successes=2},
      text='A Rebel figure may interact with a door and pass a 2-success Tech test to open it.'},
    {id='attack-terminal', kind='attackable', target='terminal', by='rebel', health=6, defence={'black'},
      text='A Rebel figure may attack the terminal (6 health, one black defence die) to destroy it.'},
    {id='wreck-terminal', kind='interact', target='terminal', by='rebel', test={attributes={'tech'}, successes=2}, destroys=true,
      text='A Rebel figure may interact with the terminal and pass a 2-success Tech test to destroy it.'},
    {id='transmission', text='At the end of round 4 the terminal sends its data unless it has been destroyed.'},
    {id='captive-ally', kind='ally', figure='captive', active=false,
      text='The captive is a Rebel figure the heroes control as an ally.'},
    {id='captive-cover', active=false,
      text='When the captive is attacked while next to a hero who could also have been the target, that hero may suffer 1 strain to become the target instead.'},
    {id='captive-escape', kind='escape', via='entrance', by='captive', active=false,
      text='The captive may escape through the entrance, which ends the mission.'},
  },

  events = {
    {id='transmission-received', when={on='endOfRound', round=4, ['if']={notFired='the-data'}},
      text='At the end of round 4, if the terminal still stands, the data has gone: the red points open, every door opens, the terminal is removed, and the guards and the prisoner come into play if they have not already.',
      effects={
        {kind='activatePoint', point='red-1'}, {kind='activatePoint', point='red-2'},
        {kind='openAllDoors'},
        {kind='removeToken', token='terminal', text='Discard the terminal.'},
        {kind='disableRule', rule='attack-terminal'}, {kind='disableRule', rule='wreck-terminal'},
        {kind='trigger', event='well-guarded'},
        {kind='trigger', event='the-prisoner'},
      }},
    {id='well-guarded',
      when={any={{on='doorOpened', match={door={'data-center-east', 'data-center-south'}}},
        {on='destroyed', match={object={'data-center-east', 'data-center-south'}}}}},
      text='The first time a door to the Data Center opens, the reserved groups deploy there.',
      effects={
        {kind='deploy', group='officer', to={area='data-center'}, text='The reserved Imperial Officer deploys in the Data Center.'},
        {kind='deploy', group='trandoshan', to={area='data-center'}, text='The reserved Trandoshan Hunters deploy in the Data Center.'},
      }},
    {id='the-prisoner',
      when={any={{on='doorOpened', door='cell-door'}, {on='destroyed', object='cell-door'}}},
      text='When the Cell door opens, the captive becomes a Rebel ally who may escape at the entrance; the Imperial player then picks one response.',
      effects={
        {kind='switchSide', figure='captive', to='rebel', controller='heroes'},
        {kind='enableRule', rule='captive-ally'}, {kind='enableRule', rule='captive-cover'}, {kind='enableRule', rule='captive-escape'},
        {kind='choose', by='imperial', options={
          {id='bleeding', text='The captive becomes Bleeding.', effects={{kind='condition', condition='bleeding', target='captive'}}},
          {id='threat', text='Gain 3 threat.', effects={{kind='threat', amount=3}}},
        }},
        {kind='revealEnding', ending='captive-escapes'}, {kind='revealEnding', ending='captive-lost'}}},
    {id='the-data', when={on='destroyed', object='terminal', ['if']={notFired='transmission-received'}},
      text='When the terminal is destroyed, the Imperial player gains 3 threat.',
      effects={{kind='threat', amount=3}}},
  },

  endings = {
    {id='captive-escapes', hidden=true, winner='rebel', when={on='escaped', match={named='captive'}},
      text='The captive escapes through the entrance: the Rebels win.',
      effects={{kind='missionCard', card='Incoming'}, {kind='xp', heroes=1}}},
    {id='captive-lost', hidden=true, winner='imperial', when={on='defeated', match={named='captive'}},
      text='The captive is defeated: the Empire wins.',
      effects={{kind='missionCard', card='Drawn In'}, {kind='xp', imperial=1}}},
    {id='heroes-wounded', winner='imperial', when={on='heroesWounded'},
      text='Every hero is wounded: the Empire wins.',
      effects={{kind='missionCard', card='Drawn In'}, {kind='xp', imperial=1}}},
  },

  -- Given whichever side wins; the last two depend on whether the heroes destroyed the terminal.
  rewards = {
    {kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1},
    {kind='credits', perHero=100, ['if']={fired='the-data'}},
    {kind='influence', amount=1, ['if']={notFired='the-data'}},
  },

  story = {
    intro = 'A captured Rebel operative is held in an Imperial facility, along with an encrypted data packet the Empire is racing to crack. The heroes must free him, and stop the data getting out if they can.',
    rebelWin = 'The operative recovers and points the Rebels to a hidden cache of stolen weapon plans.',
    imperialWin = 'The heroes leave without the operative, though his stolen plans still reach Rebel hands by another route.',
  },
}

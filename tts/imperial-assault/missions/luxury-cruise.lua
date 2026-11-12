-- Luxury Cruise, a grey side mission of the Core campaign, in Buddy's mission format (missions/FORMAT.md), with the
-- official FAQ's correction applied. Drafted on 12 November 2026 from the mission entry in The User's copy of the Core
-- Campaign Guide (page 19) and the FAQ. In our own words: numbers, ids and squares only, no wording from the book or
-- the FAQ. Squares are on the mission's grid, maps/luxury-cruise.lua.
--
-- FAQ: the doors are locked to Rebel figures (not only heroes), and any Rebel figure may open one by interacting with
-- it, testing Strength or Tech.
IAMissions = IAMissions or {}

local TERMINALS = {'terminal-north', 'terminal-north-west', 'terminal-centre', 'terminal-east', 'terminal-south-west'}
local DOORS = {'west-door', 'north-door', 'east-door', 'closet-door'}

local closeOptions, locked = {}, {}
for _,door in ipairs(DOORS) do
  closeOptions[#closeOptions+1] = {id='close-'..door, text='Close '..door..'.', effects={{kind='closeDoor', door=door}}}
  locked[door] = {rebel=false}
end

local events = {
  {id='sound-the-alarm', repeating=true, when={on='endOfRound'},
    text='At the end of each round the Imperial player closes a door or makes an attack.',
    effects={{kind='choose', by='imperial', options={
      {id='close-a-door', text='Close one door.',
        effects={{kind='choose', by='imperial', text='Which door?', options=closeOptions}}},
      {id='attack', text='One Imperial figure makes one attack.',
        effects={{kind='interrupt', actions={'attack'}, figure='one Imperial figure of the Imperial player\'s choosing'}}},
    }}}},
  {id='secure-the-ship', when={on='endOfRound', round=2},
    text='At the end of round 2 the ship\'s guards arrive.',
    effects={{kind='deploy', group='royalGuard', to={point='green'}, text='The reserved Royal Guards deploy at the green point.'}}},
  {id='desperation', repeating=true, limit=5, when={on='secured', match={kind='terminal'}},
    text='Each time a terminal is secured, threat rises by the threat level.',
    effects={{kind='threat', amount={threatLevel=1}}}},
}
-- A secured terminal's token is discarded.
for _,id in ipairs(TERMINALS) do
  events[#events+1] = {id='secured-'..id, when={on='secured', match={target=id}},
    text='A secured terminal is discarded.', effects={{kind='removeToken', token=id}}}
end

IAMissions['luxury-cruise'] = {
  id = 'luxury-cruise', name = 'Luxury Cruise', campaign = 'core', kind = 'side mission (grey)',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 19 (The User\'s copy) and the official FAQ, read 12 November 2026',

  map = {
    grid = 'luxury-cruise',
    objects = {
      {id='terminal-north', kind='terminal', at='5,1'},
      {id='terminal-north-west', kind='terminal', at='1,3'},
      {id='terminal-centre', kind='terminal', at='6,6'},
      {id='terminal-east', kind='terminal', at='9,7'},
      {id='terminal-south-west', kind='terminal', at='2,14'},
      {id='west-door', kind='door', at={'1,4 S', '2,4 S'}, locked='rebel'},
      {id='north-door', kind='door', at={'5,4 S', '6,4 S'}, locked='rebel'},
      {id='east-door', kind='door', at={'7,6 E', '7,7 E'}, locked='rebel'},
      {id='closet-door', kind='door', at={'7,10 E', '7,11 E'}, locked='rebel'},
      {id='crate-1', kind='crate', at='7,4'}, {id='crate-2', kind='crate', at='1,8'},
      {id='crate-3', kind='crate', at='8,9'}, {id='crate-4', kind='crate', at='3,12'},
    },
    points = {
      {id='entrance', kind='entrance', at='6,9'},
      {id='green', kind='deployment', colour='green', at='1,7'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- a default for tests; in a campaign the log's current threat level is used
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    initial = {'officer', 'probeDroid', 'stormtrooper', 'stormtrooperElite'},
    reserved = {'royalGuard'},
    open = 3,
    openExclude = {'hunter'},  -- read from the deployment box's icon; the needs note flags it as worth a second look
    positions = {
      officer = {'2,3'},
      probeDroid = {'10,9'},
      stormtrooper = {'1,13', '3,14', '2,15'},
      stormtrooperElite = {'6,2', '3,4', '4,4'},
    },
  },

  rules = {
    {id='doors-locked', kind='locked', to='rebel', doors='all', allow=locked,
      text='The doors are locked to Rebel figures (FAQ).'},
    {id='open-doors', kind='interact', target='door', by='rebel', test={attributes={'strength', 'tech'}, successes=1},
      text='A Rebel figure may interact with a door, testing Strength or Tech, to open it (FAQ).'},
    {id='secure-terminals', kind='control', target='terminal', side='rebel', how='adjacent', when='endOfRound',
      text='At the end of each round a terminal is secured if one or more Rebel figures, and no other figures, are next to it. Its token is then discarded.'},
  },

  events = events,

  endings = {
    {id='ship-secured', winner='rebel', when={on='secured', all='terminal'},
      text='Every terminal is secured: the Rebels win.',
      effects={{kind='rewardCard', card='Allied Operations', to='rebel', choice='rebel',
        text='The Rebels choose one hero to take the Allied Operations reward card.'}}},
    {id='heroes-wounded', winner='imperial', when={on='heroesWounded'},
      text='Every hero is wounded: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'The heroes board a luxury liner and must take its five control terminals before the Imperial guards on board can stop them.',
    rebelWin = 'Every terminal is in Rebel hands and the ship is theirs.',
    imperialWin = 'The guards hold the ship and the heroes are driven off.',
  },
}

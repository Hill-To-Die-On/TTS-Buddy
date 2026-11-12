-- Last Stand, the Core Set campaign's finale after a Rebel win, in Buddy's mission format (missions/FORMAT.md).
-- Checked on 12 November 2026 against the mission entry in The User's copy of the Core Campaign Guide (pages 40 and
-- 41); the FAQ prints no correction for it. In our own words: numbers, ids and squares only, no wording from the book.
-- Squares are on the mission's grid, maps/last-stand.lua.
--
-- The guide does not number the doors on its map. The first door is the one into the Warehouse's lower room (the
-- only door the heroes can reach from the desert), the second the one from the room above the hall into the hall
-- (the only one reachable after the first), and the doors to the Command Center are the two into tile 23A.
IAMissions = IAMissions or {}
local LOCKED = {['first-door']=false, ['second-door']=false, ['reception-door']=false, ['medical-door']=false}

-- A door counts as opened when it is opened by a test or destroyed by attacks.
local function opens(door) return {any={{on='doorOpened', door=door}, {on='destroyed', match={object=door}}}} end
local function opensAfter(event, doors)
  local list = {}
  for _,door in ipairs(doors) do
    list[#list+1] = {on='doorOpened', door=door, ['if']={fired=event}}
    list[#list+1] = {on='destroyed', match={object=door}, ['if']={fired=event}}
  end
  return {any=list}
end

IAMissions['last-stand'] = {
  id = 'last-stand', name = 'Last Stand', campaign = 'core', kind = 'finale',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide pages 40 and 41 (The User\'s copy), read 12 November 2026; no FAQ entry',

  map = {
    grid = 'last-stand',
    areas = {'warehouse', 'reception-chamber', 'command-center', 'medical-center'},
    objects = {
      {id='first-door', kind='door', at={'9,10 E', '9,11 E'}, locked='all', leadsTo='warehouse'},
      {id='second-door', kind='door', at={'14,9 S', '15,9 S'}, locked='all'},
      {id='reception-door', kind='door', at={'9,14 S', '10,14 S'}, locked='all', leadsTo='command-center'},
      {id='medical-door', kind='door', at={'11,16 E', '11,17 E'}, locked='all', leadsTo='command-center'},
      {id='crate-1', kind='crate', at='2,9'}, {id='crate-2', kind='crate', at='12,9'},
      {id='crate-3', kind='crate', at='9,18'}, {id='crate-4', kind='crate', at='14,19'},
    },
    points = {
      {id='entrance', kind='entrance', at='8,4'},
      {id='green-1', kind='deployment', colour='green', at='1,7'},
      {id='green-2', kind='deployment', colour='green', at='9,10'},
      {id='blue-1', kind='deployment', colour='blue', at='8,7', active=false},
      {id='blue-2', kind='deployment', colour='blue', at='15,9', active=false},
      {id='yellow-1', kind='deployment', colour='yellow', at='17,15', active=false},
      {id='yellow-2', kind='deployment', colour='yellow', at='17,19', active=false},
      {id='red', kind='deployment', colour='red', at='10,16', active=false}, -- used once, for Vader; never opened
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- the default for testing; in play it comes from the campaign log
    heroes = 'entrance',
    initial = {'ewebElite', 'royalGuard', 'stormtrooper'},
    reserved = {'vader', 'officer', 'probeDroid', 'probeDroid', 'royalGuardElite', 'stormtrooper'},
    open = 2,
    positions = {
      ewebElite = {'2,8'},             -- the guide draws its token as a long oval over 2,8 and 3,8
      royalGuard = {'7,9', '6,10'},
      stormtrooper = {'2,3', '3,4', '4,4'},
    },
  },

  rules = {
    {id='doors-locked', kind='locked', to='all', doors='all', allow=LOCKED,
      text='Every door is locked: it opens only when Rebels destroy it or a hero opens it with a test.'},
    {id='attack-doors', kind='attackable', target='door', by='rebel', health=5, defence={'black'},
      text='A Rebel figure may attack a door: 5 health, one black defence die.'},
    {id='open-doors', kind='interact', target='door', by='hero', test={attributes={'tech'}, successes=1},
      text='A hero may interact with a door and test Tech to open it.'},
    -- Darth Vader, from End of the Line on.
    {id='vader-health', kind='modify', figure='vader', mods={health=8}, active=false,
      abilities={{id='move-and-attack', action=true, text='Special action: move up to 2 spaces, then attack.'}},
      text='Darth Vader has 8 more health and a special action: move up to 2 spaces, then attack.'},
    {id='vader-acts-after-heroes', kind='actsAfter', figure='vader', after='hero', actions=1, active=false,
      text='Darth Vader does not activate as normal: he performs 1 action after each hero\'s activation.'},
    {id='vader-immune', kind='immune', figure='vader', active=false,
      text='Darth Vader cannot receive conditions.'},
    {id='vader-block', kind='spendThreat', cost=2, ['for']='block', figure='vader', block=2, active=false,
      text='When an attack targeting Darth Vader is declared, the Imperial player may spend 2 threat to add 2 block to his defence results.'},
  },

  events = {
    {id='welcoming-party', when=opens('first-door'),
      text='The first time the first door opens: guards in the Warehouse, and the blue points take over from the green.',
      effects={
        {kind='deploy', group='royalGuardElite', to={area='warehouse'}, text='The reserved Elite Royal Guards deploy in the Warehouse.'},
        {kind='deploy', group='probeDroid', to={area='warehouse'}, text='One reserved Probe Droid deploys in the Warehouse.'},
        {kind='activatePoint', point='blue-1'}, {kind='activatePoint', point='blue-2'},
        {kind='deactivatePoint', point='green-1'}, {kind='deactivatePoint', point='green-2'},
      }},
    {id='defenses-breached', when=opensAfter('welcoming-party', {'second-door'}),
      text='The first time the second door opens: reserves in the Medical Center and the Reception Chamber, and the yellow points take over from the blue.',
      effects={
        {kind='deploy', group='officer', to={area='medical-center'}, text='The reserved Imperial Officer deploys in the Medical Center.'},
        {kind='deploy', group='probeDroid', to={area='medical-center'}, text='The other reserved Probe Droid deploys in the Medical Center.'},
        {kind='deploy', group='stormtrooper', to={area='reception-chamber'}, text='Then the reserved Stormtroopers deploy in the Reception Chamber.'},
        {kind='activatePoint', point='yellow-1'}, {kind='activatePoint', point='yellow-2'},
        {kind='deactivatePoint', point='blue-1'}, {kind='deactivatePoint', point='blue-2'},
      }},
    {id='end-of-the-line', when=opensAfter('defenses-breached', {'reception-door', 'medical-door'}),
      text='The first time a door to the Command Center opens: Darth Vader takes the field, the first and second doors shut, and the mission now ends when he falls.',
      effects={
        {kind='deploy', group='vader', to={point='red'}, text='Darth Vader deploys at the red point.'},
        {kind='closeDoor', door='first-door', locked='all', restore=true},
        {kind='closeDoor', door='second-door', locked='all', restore=true},
        {kind='enableRule', rule='vader-health'}, {kind='enableRule', rule='vader-acts-after-heroes'},
        {kind='enableRule', rule='vader-immune'}, {kind='enableRule', rule='vader-block'},
        {kind='revealEnding', ending='vader-defeated'}}},
  },

  endings = {
    {id='vader-defeated', hidden=true, winner='rebel', when={on='defeated', match={unit='vader'}},
      text='Darth Vader is defeated: the Rebels win the campaign.',
      effects={{kind='winCampaign', side='rebel'}}},
    {id='outlasted', winner='imperial', when={any={{on='endOfRound', round=12}, {on='heroesWounded'}}},
      text='Round 12 ends, or every hero is wounded: the Empire wins the campaign.',
      effects={{kind='winCampaign', side='imperial'}}},
  },

  rewards = {}, -- the finale prints none: the campaign is over

  story = {
    intro = 'While the fleets clash overhead, the heroes follow General Weiss down to an Imperial base, hoping to take him alive.',
    rebelWin = 'The heroes hold Darth Vader off until the base tears itself apart, and fly out past the wreck of the Imperial fleet.',
    imperialWin = 'Vader overpowers the heroes one by one; the survivors are tried for treason on Coruscant.',
  },
}

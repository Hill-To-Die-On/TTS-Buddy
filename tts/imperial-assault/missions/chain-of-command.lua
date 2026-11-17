-- Chain of Command, a Core Set campaign story mission, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (pages 36 and 37),
-- with the FAQ's correction applied. In our own words: numbers, ids and squares only, no wording from the book.
-- Squares are on the mission's grid, maps/chain-of-command.lua.
--
-- FAQ: the third briefing rule is corrected so that the door is locked to Rebel figures (not only heroes) and any
-- Rebel figure may interact with it to open it. The test is "2 Strength or Tech": the Rules Reference (Attribute
-- Tests) reads a number before the icons as two successes from either attribute, with strain left on a failed try,
-- not as two actions.
--
-- Weiss: the elite Imperial Officer is Weiss on foot (mission figure weiss-officer, with his bonuses). At the end of
-- round 2 the reserved General Weiss card deploys as the inactive AT-ST on the four red points; when Weiss boards it
-- the officer leaves and General Weiss (unit weiss, still pending in IATactics.UNITS) activates normally, kept to the
-- Hangar.
IAMissions = IAMissions or {}
IAMissions['chain-of-command'] = {
  id = 'chain-of-command', name = 'Chain of Command', campaign = 'core', kind = 'story mission',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide pages 36 and 37 (The User\'s copy), with the FAQ\'s correction to the door rule; drafted 12 November 2026',

  map = {
    grid = 'chain-of-command',   -- IAMap.maps['chain-of-command']
    placement = nil,             -- the mod's table: the model fits offline (D3), no placement file yet
    areas = {'operations-room', 'hangar'},
    objects = {
      {id='terminal-1', kind='terminal', at='10,4'},
      {id='terminal-2', kind='terminal', at='3,11'},
      {id='terminal-3', kind='terminal', at='11,14'},
      {id='operations-door', kind='door', at={'1,3 S', '2,3 S'}, locked='rebel', leadsTo='operations-room'},
      {id='crate-1', kind='crate', at='3,1'}, {id='crate-2', kind='crate', at='5,4'},
      {id='crate-3', kind='crate', at='1,8'}, {id='crate-4', kind='crate', at='9,12'},
    },
    points = {
      {id='entrance', kind='entrance', at='12,11'},
      {id='green-1', kind='deployment', colour='green', at='1,7'},
      {id='green-2', kind='deployment', colour='green', at='6,13'},
      {id='green-3', kind='deployment', colour='green', at='13,10'},
      -- The four red points (8,7 9,7 8,8 9,8) sit on the Hangar's impassable shaft, which the map format will not hold
      -- as points; they are the grid's redPoints, and Vulnerable deploys onto them through the Hangar area.
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- for testing; in play it comes from the campaign log
    heroes = 'entrance',
    initial = {'officer', 'officerElite', 'probeDroid', 'royalGuard', 'stormtrooper', 'stormtrooperElite'},
    reserved = {'weiss'},
    open = 2, openExclude = {'hunter'},
    positions = {
      officerElite = {'2,2'},   -- Weiss, in the Operations Room
      royalGuard = {'1,4', '2,4'},
      stormtrooper = {'4,5', '2,6', '3,7'},
      officer = {'7,5'},
      probeDroid = {'5,8'},
      stormtrooperElite = {'5,10', '7,10', '8,11'},
    },
  },

  flags = {aboard=false},

  figures = {
    {id='weiss-officer', name='Weiss (on foot)', unit='officerElite', side='imperial', mods={health=6, speed=1},
      text='The elite Imperial Officer is Weiss: +6 health and +1 speed, +2 damage on each of his attack results and +1 block on each of his defence results.'},
    {id='general-weiss', name='General Weiss (AT-ST)', unit='weiss', side='imperial',
      text='The reserved General Weiss card: deployed as the inactive AT-ST, then Weiss\'s walker once he boards.'},
  },

  rules = {
    {id='weiss-bonuses', kind='modify', figure='weiss-officer', mods={health=6, speed=1},
      abilities={{id='weiss-damage', text='+2 damage on each attack result.'}, {id='weiss-block', text='+1 block on each defence result.'}},
      text='Weiss on foot: +6 health, +1 speed, +2 damage on his attack results, +1 block on his defence results.'},
    {id='terminal-threat', kind='interact', target='terminal', by='imperial',
      text='An Imperial figure may interact with a terminal to raise threat by 2; each terminal once a round.'},
    {id='door-locked', kind='locked', to='rebel', doors={'operations-door'},
      text='The door is locked to Rebel figures (FAQ: Rebel figures, not only heroes).'},
    {id='open-door', kind='interact', target='operations-door', by='rebel', test={attributes={'strength', 'tech'}, successes=2},
      text='A Rebel figure may interact with the door and test Strength or Tech, needing 2 successes; on a pass it opens (FAQ: any Rebel figure).'},
    {id='attack-terminals', kind='attackable', target='terminal', by='rebel', health=8, defence={'black'},
      text='Rebel figures may attack the terminals: 8 health, one black defence die.'},
    {id='inactive-atst', kind='interact', target='general-weiss', by='weiss-officer', active=false,
      text='The inactive AT-ST is an Imperial figure that cannot move or attack but may be attacked. Weiss on foot may interact with it to board.'},
    {id='hangar-only', kind='restrict', figure='general-weiss', area='hangar', active=false,
      text='General Weiss activates as a normal group and cannot leave the Hangar.'},
    {id='weiss-repair', kind='spendThreat', cost=2, ['for']='General Weiss recovers 5 damage at the start of his activation', active=false,
      text='At the start of General Weiss\'s activation, the Imperial player may spend 2 threat for him to recover 5 damage.'},
    {id='weiss-armour', kind='spendThreat', cost=2, ['for']='+3 block on the defence results of an attack on General Weiss', active=false,
      text='When an attack on General Weiss is declared, the Imperial player may spend 2 threat to add 3 block to the defence results.'},
  },

  events = {
    {id='terminal-used', repeating=true, when={on='interacted', match={kind='terminal', side='imperial'}},
      text='An Imperial figure uses a terminal (each terminal once a round): threat rises by 2.',
      effects={{kind='threat', amount=2}}},
    {id='vulnerable', when={on='endOfRound', round=2},
      text='Vulnerable: at the end of round 2 an empty AT-ST arrives on the red points, and Weiss is spurred on.',
      effects={
        {kind='deploy', group='weiss', to={area='hangar'}, squares={'8,7', '9,7', '8,8', '9,8'},
          text='Deploy the reserved General Weiss figure with its base covering all four red points: the inactive AT-ST.'},
        {kind='enableRule', rule='inactive-atst'},
        {kind='choose', by='imperial', options={
          {id='rally', text='Weiss recovers 5 damage and gains 3 movement points.',
            effects={{kind='heal', amount=5, target='weiss-officer'},
              {kind='instruction', text='Weiss on foot gains 3 movement points.'}}},
          {id='open-fire', text='Weiss interrupts to perform 2 attacks.',
            effects={{kind='interrupt', actions={'attack', 'attack'}, figure='weiss-officer'}}},
        }},
      }},
    {id='invulnerable', when={on='interacted', match={target='general-weiss'}},
      text='Invulnerable: Weiss boards the AT-ST.',
      effects={
        {kind='instruction', text='Remove the Weiss officer figure and set its deployment card aside.'},
        {kind='setFlag', flag='aboard'},
        {kind='heal', amount=5, target='general-weiss'},
        {kind='instruction', text='General Weiss gains 3 movement points.'},
        {kind='disableRule', rule='inactive-atst'},
        {kind='enableRule', rule='hangar-only'},
        {kind='enableRule', rule='weiss-repair'},
        {kind='enableRule', rule='weiss-armour'},
      }},
  },

  endings = {
    {id='weiss-defeated', winner='rebel',
      -- The empty AT-ST falling before Weiss boards does not end the mission: only General Weiss after boarding.
      when={any={{on='defeated', match={named='weiss-officer'}}, {on='defeated', match={named='general-weiss'}, ['if']={flag='aboard'}},
        {on='defeated', match={unit='weiss'}, ['if']={flag='aboard'}}}},
      text='Weiss is defeated, on foot or in the AT-ST after boarding it: the Rebels win.',
      effects={
        {kind='missionCard', card='Last Stand'}, {kind='xp', heroes=1},
        -- the additional reward that depends on how the mission went
        {kind='credits', perHero=100, ['if']={notFired='invulnerable'}},
        {kind='influence', amount=1, ['if']={fired='invulnerable'}},
      }},
    {id='wounded', winner='imperial', when={on='heroesWounded'},
      text='Every hero is wounded: the Empire wins.',
      effects={
        {kind='missionCard', card='Desperate Hour'}, {kind='xp', imperial=1},
        {kind='influence', amount=1},   -- the additional reward's "otherwise": Weiss was not defeated before boarding
      }},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'The heroes slip into General Weiss\'s base on Coruscant, hoping to capture him and the weapon plans he guards.',
    rebelWin = 'Weiss falls, but his files reveal the weapon was a lure: the Empire is laying a trap for the Rebel fleet.',
    imperialWin = 'Weiss rallies his troops and the heroes blow their escape route to get away.',
  },
}

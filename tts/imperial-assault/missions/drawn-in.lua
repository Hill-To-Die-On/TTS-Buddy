-- Drawn In, a Core Set campaign story mission, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (pages 34 and 35),
-- with the FAQ's correction applied. In our own words: numbers, ids and squares only, no wording from the book.
-- Squares are on the mission's grid, maps/drawn-in.lua.
--
-- FAQ: the second briefing rule is corrected so that the doors are locked to Rebel figures (not only heroes) and any
-- Rebel figure may interact with a door (Strength or Tech) to open it.
--
-- Subdue: the Imperial player picks one option at its printed threat cost (0, 1, 1 or 2), then may pay 1 threat more
-- for a second, different option. The page does not say whether the second option also pays its own cost; we read
-- it as yes. Spending threat is written as a threat effect with a negative amount.
IAMissions = IAMissions or {}

local function subdueOptions(prefix, extra)
  local function cost(n, also)
    local list = {}
    if n+extra>0 then list[1] = {kind='threat', amount=-(n+extra), text='The Imperial player spends '..(n+extra)..' threat.', ['if']=also} end
    return list
  end
  local function opt(id, text, n, effects, also)
    local list = cost(n, also)
    for _,e in ipairs(effects) do list[#list+1] = e end
    return {id=prefix..id, text=text, effects=list}
  end
  return {
    opt('door', 'Open or close one door.', 0,
      {{kind='instruction', text='The Imperial player opens or closes one door of his choice.'}}),
    opt('crate', 'Pick a crate: each Imperial figure within 3 spaces of it recovers 2 damage.', 1,
      {{kind='heal', amount=2, within=3, target='imperial', text='Each Imperial figure within 3 spaces of the chosen crate recovers 2 damage.'}}),
    opt('troopers', 'Pick a Stormtrooper group: each of its figures may make 1 move or 1 attack.', 1,
      {{kind='interrupt', actions={'move-or-attack'}, figure='stormtrooper', text='Each figure of the chosen Stormtrooper group may perform 1 move or 1 attack.'}}),
    opt('champion', 'If the Royal Guard Champion is on the map, he may perform 1 action.', 2,
      {{kind='interrupt', actions={'any'}, figure='royalGuardChampion', ['if']={fired='arrival'},
        text='The Royal Guard Champion performs 1 action.'}}, {fired='arrival'}),
  }
end
local second = subdueOptions('extra-', 1)
table.insert(second, 1, {id='no-extra', text='No second option.', effects={}})

IAMissions['drawn-in'] = {
  id = 'drawn-in', name = 'Drawn In', campaign = 'core', kind = 'story mission',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide pages 34 and 35 (The User\'s copy), with the FAQ\'s correction to the door rule; drafted 12 November 2026',

  map = {
    grid = 'drawn-in',   -- IAMap.maps['drawn-in']
    placement = nil,     -- the mod's table: the model fits offline (D3), no placement file yet
    areas = {},          -- the guide names no areas on this map
    objects = {
      {id='terminal-1', kind='terminal', at='2,4'},   -- the four power stations
      {id='terminal-2', kind='terminal', at='12,7'},
      {id='terminal-3', kind='terminal', at='8,12'},
      {id='terminal-4', kind='terminal', at='2,14'},
      {id='door-west', kind='door', at={'3,3 E', '3,4 E'}, locked='rebel'},
      {id='door-east', kind='door', at={'9,3 E', '9,4 E'}, locked='rebel'},
      {id='door-hub-west', kind='door', at={'4,8 E', '4,9 E'}, locked='rebel'},
      {id='door-hub-east', kind='door', at={'8,8 E', '8,9 E'}, locked='rebel'},
      {id='crate-1', kind='crate', at='3,6'}, {id='crate-2', kind='crate', at='13,4'},
      {id='crate-3', kind='crate', at='9,11'}, {id='crate-4', kind='crate', at='4,12'},
    },
    points = {
      {id='entrance', kind='entrance', at='6,4'},
      {id='green-1', kind='deployment', colour='green', at='12,1'},
      {id='green-2', kind='deployment', colour='green', at='12,10'},
      {id='green-3', kind='deployment', colour='green', at='3,10'},
      {id='green-4', kind='deployment', colour='green', at='9,14'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,       -- for testing; in play it comes from the campaign log
    heroes = 'entrance',
    initial = {'eweb', 'officerElite', 'stormtrooper', 'stormtrooper'},
    reserved = {'royalGuardChampion'},
    open = 4, openExclude = {'hunter'},
    -- Two Stormtrooper groups start on the map.
    positions = {
      stormtrooper = {{'4,2', '6,2', '8,3'}, {'4,4', '5,6', '7,6'}},
      eweb = {'6,13'},     -- its printed token covers 6,13 and 6,14
      officerElite = {'7,14'},
    },
  },

  counters = {stations=0},   -- power stations destroyed

  rules = {
    {id='power-stations', kind='attackable', target='terminal', by='rebel', health=8, defence={'black'},
      text='The terminals are power stations. Rebel figures may attack them: 8 health, one black defence die.'},
    {id='doors-locked', kind='locked', to='rebel', doors='all',
      text='Doors are locked to Rebel figures (FAQ: Rebel figures, not only heroes).'},
    {id='open-door', kind='interact', target='door', by='rebel', test={attributes={'strength', 'tech'}, successes=1},
      text='A Rebel figure may interact with a door and test Strength or Tech; on a pass the door opens (FAQ: any Rebel figure).'},
    {id='captured-not-withdrawn', kind='incapacitate', who='heroes', actions=1,
      text='A hero who would withdraw is incapacitated instead: when he activates he has 1 action, and may only move with it.'},
    {id='departure',
      text='When all 4 power stations are destroyed and every hero is on or next to the entrance, the heroes depart.'},
    {id='alarms', active=false,
      text='Raise the Alarms: at the start of each Status Phase the Imperial player gains 3 more threat.'},
  },

  events = {
    {id='station-down', repeating=true, when={on='destroyed', match={kind='terminal'}},
      text='A power station is destroyed.',
      effects={{kind='addCounter', counter='stations', by=1}}},
    {id='subdue', repeating=true, when={on='endOfRound'},
      text='Subdue: at the end of each round the Imperial player picks one option, then may pay 1 threat for a second, different one.',
      effects={
        {kind='choose', by='imperial', text='Subdue: pick one option at its cost.', options=subdueOptions('', 0)},
        {kind='choose', by='imperial', text='Subdue: pay 1 threat more for a second, different option, or none.', options=second},
      }},
    {id='arrival', when={state={counter='stations', atLeast=2}},
      text='Arrival: once 2 power stations are destroyed, the Royal Guard Champion comes in.',
      effects={
        {kind='deploy', group='royalGuardChampion', to={points={'green-1', 'green-2', 'green-3', 'green-4'}, choice='imperial'},
          text='Deploy the reserved Royal Guard Champion (the entry names no point: any active deployment point).'},
      }},
    {id='raise-the-alarms', when={on='endOfRound', round=5},
      text='Raise the Alarms: at the end of round 5, threat starts rising faster.',
      effects={{kind='enableRule', rule='alarms'}}},
    {id='alarm-threat', repeating=true, when={on='endOfRound', fromRound=6, ['if']={fired='raise-the-alarms'}},
      text='At the start of each Status Phase after Raise the Alarms, the Imperial player gains 3 more threat.',
      effects={{kind='threat', amount=3}}},
  },

  endings = {
    {id='departed', winner='rebel', when={on='heroesAt', match={target='entrance'}, ['if']={counter='stations', atLeast=4}},
      text='Every power station is destroyed and every hero is on or next to the entrance: the heroes depart and the Rebels win.',
      effects={
        {kind='missionCard', card='Chain of Command'}, {kind='xp', heroes=1},
        -- the additional reward that depends on how the mission went (kept here: rewards cannot see which ending held)
        {kind='credits', perHero=100, ['if']={notFired='raise-the-alarms'}},
        {kind='influence', amount=1, ['if']={fired='raise-the-alarms'}},
      }},
    {id='wounded', winner='imperial', when={on='heroesWounded'},
      text='Every hero is wounded: the Empire wins and the heroes are taken prisoner.',
      effects={
        {kind='missionCard', card='The Source'}, {kind='xp', imperial=1}, {kind='forcedMission', mission='captured'},
        {kind='influence', amount=1},   -- the additional reward's "otherwise": the heroes did not depart
      }},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'A Star Destroyer drags the heroes\' ship aboard. To break the tractor beam they must knock out four power stations and get back to their ship.',
    rebelWin = 'The stations fail and the heroes fight back to their ship, slipping away from the Star Destroyer.',
    imperialWin = 'Worn down by endless troopers, the heroes are overpowered and taken prisoner.',
  },
}

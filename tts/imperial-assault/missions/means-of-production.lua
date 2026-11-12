-- Means of Production, an agenda mission of the Core campaign (agenda set Imperial Industry), in Buddy's mission
-- format (missions/FORMAT.md), with the official FAQ's correction applied. Drafted on 12 November 2026 from the
-- mission entry in The User's copy of the Core Campaign Guide (page 20), the FAQ and the agenda card in the Workshop
-- mod's deck. In our own words: numbers, ids and squares only, no wording from the book, the FAQ or the card. Squares
-- are on the mission's grid, maps/means-of-production.lua.
--
-- FAQ: any Rebel figure, not only a hero, may attack a door (health twice the threat level, one black defence die).
IAMissions = IAMissions or {}

local DOORS = {'hangar-north-door', 'core-door', 'hangar-east-door'}
local COLOURS = {'blue', 'red', 'green', 'yellow'}

-- What one reactive defence token does once the Imperial player has put it by a door.
local function onDoor(colour, door)
  if colour=='blue' then
    return {
      {kind='addCounter', counter='blue-'..door, by=1},
      {kind='setHealth', target=door, health={threatLevel=4}, ['if']={counter='blue-'..door, equals=1}},
      {kind='setHealth', target=door, health={threatLevel=6}, ['if']={counter='blue-'..door, equals=2}},
      {kind='instruction', text='That door gains health equal to twice the threat level.'},
    }
  elseif colour=='red' then
    return {{kind='addCounter', counter='red-'..door, by=1},
      {kind='instruction', text='When that door opens, threat rises by the threat level.'}}
  elseif colour=='green' then
    return {{kind='setFlag', flag='green-'..door, text='After each attack on that door resolves, the attacker suffers 2 damage (event burn-'..door..').'}}
  else
    return {{kind='addCounter', counter='yellow-'..door, by=1},
      {kind='instruction', text='When that door opens, each hero within 5 spaces of it tests Strength and is stunned on a failure.'}}
  end
end

-- The eight tokens, two of each colour, each placed once over the mission (choose once): first the token, then the door.
local tokenOptions = {}
for _,colour in ipairs(COLOURS) do
  for n=1,2 do
    local doorOptions = {}
    for _,door in ipairs(DOORS) do
      doorOptions[#doorOptions+1] = {id=door, text='Put it by '..door..'.', effects=onDoor(colour, door)}
    end
    tokenOptions[#tokenOptions+1] = {id=colour..'-'..n, text='Place a '..colour..' token.',
      effects={{kind='choose', by='imperial', text='Which door does it guard?', options=doorOptions}}}
  end
end

-- What happens when a door with red or yellow tokens by it opens.
local doorEvents = {}
local counters = {}
for _,door in ipairs(DOORS) do
  for _,c in ipairs({'blue', 'red', 'yellow'}) do counters[c..'-'..door] = 0 end
  doorEvents[#doorEvents+1] = {id='red-'..door, when={on='doorOpened', door=door, ['if']={counter='red-'..door, atLeast=1}},
    text='A red token by the door that opened: threat rises by the threat level for each.',
    effects={
      {kind='threat', amount={threatLevel=1}, ['if']={counter='red-'..door, equals=1}},
      {kind='threat', amount={threatLevel=2}, ['if']={counter='red-'..door, atLeast=2}},
    }}
  doorEvents[#doorEvents+1] = {id='yellow-'..door, when={on='doorOpened', door=door, ['if']={counter='yellow-'..door, atLeast=1}},
    text='A yellow token by the door that opened: each hero within 5 spaces tests Strength.',
    effects={
      {kind='test', attributes={'strength'}, successes=1, who='each hero within 5 spaces of the door', repeatFor='yellow-'..door,
        pass={}, fail={{kind='condition', condition='stunned', target='that hero'}}},
    }}
end
local flags = {}
for _,door in ipairs(DOORS) do flags['green-'..door] = false end
-- A green token by a door burns whoever attacks it, after each attack resolves (doorAttacked).
for _,door in ipairs(DOORS) do
  doorEvents[#doorEvents+1] = {id='burn-'..door, when={on='doorAttacked', door=door, ['if']={flag='green-'..door}}, repeating=true,
    text='A green token by the door: the attacker suffers 2 damage.',
    effects={{kind='damage', amount=2, target='attacker'}}}
end

local events = {
  {id='guarded', when={on='doorOpened', match={door={'hangar-north-door', 'hangar-east-door'}}},
    text='The first time a door to the Hangar opens, its defenders wake.',
    effects={
      {kind='activatePoint', point='red-west'}, {kind='activatePoint', point='red-east'},
      {kind='deploy', group='eweb', to={point='yellow'}, text='The reserved E-Web Engineer deploys at the yellow point.'},
      {kind='trigger', event='reactive-defences', text='Resolve Reactive Defences once now.'},
    }},
  {id='reactive-defences', repeating=true, when={on='endOfRound'},
    text='The Imperial player places one reactive defence token of his choice by any door.',
    effects={{kind='choose', by='imperial', once=true, text='Which token?', options=tokenOptions}}},
}
for _,e in ipairs(doorEvents) do events[#events+1] = e end

IAMissions['means-of-production'] = {
  id = 'means-of-production', name = 'Means of Production', campaign = 'core', kind = 'agenda mission',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 20 (The User\'s copy) and the official FAQ, read 12 November 2026; agenda card from the mod\'s deck',

  -- The agenda card that brings this mission in. The Imperial player buys it during the agenda step; the campaign
  -- session owns buying it. It joins the active side missions; if the heroes play another side mission instead, the
  -- card is discarded and the Empire takes its reward anyway.
  agenda = {set='Imperial Industry', influence=3, play='side', reward='Imperial Industry',
    text='Bought for 3 influence. It sits among the active side missions; if the heroes resolve another side mission first, the Empire takes the Imperial Industry reward card regardless.'},

  map = {
    grid = 'means-of-production',
    areas = {'hangar'},
    objects = {
      {id='hangar-north-door', kind='door', at={'8,6 S', '9,6 S'}, locked='all', leadsTo='hangar'},
      {id='core-door', kind='door', at={'12,2 S', '13,2 S'}, locked='all'},
      {id='hangar-east-door', kind='door', at={'11,9 E', '11,10 E'}, locked='all', leadsTo='hangar'},
      {id='crate-1', kind='crate', at='6,9'}, {id='crate-2', kind='crate', at='14,4'},
    },
    points = {
      {id='entrance', kind='entrance', at='1,6'},
      {id='green', kind='deployment', colour='green', at='8,2'},
      {id='yellow', kind='deployment', colour='yellow', at='6,12'},
      {id='red-west', kind='deployment', colour='red', at='8,16', active=false},
      {id='red-east', kind='deployment', colour='red', at='13,15', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- a default for tests; in a campaign the log's current threat level is used
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    initial = {'probeDroid', 'stormtrooper'},
    reserved = {'eweb'},
    open = 3,
    positions = {
      probeDroid = {'3,2'},
      stormtrooper = {'7,3', '9,4', '8,5'},
    },
    special = 'Set aside eight neutral mission tokens, two each of blue, red, green and yellow, for Reactive Defences.',
  },

  counters = counters,
  flags = flags,

  tokens = {
    {id='data-core', kind='objective', colour='red', side='imperial', at='13,1'},
  },

  rules = {
    {id='doors-locked', kind='locked', to='all', doors='all',
      allow={['hangar-north-door']=false, ['core-door']=false, ['hangar-east-door']=false},
      text='Every door is locked.'},
    {id='attack-doors', kind='attackable', target='door', by='rebel', health={threatLevel=2}, defence={'black'},
      text='Any Rebel figure may attack a door: health twice the threat level, one black defence die (FAQ).'},
    {id='destroy-core', kind='interact', target='data-core', by='rebel',
      text='The Imperial mission token is the data core. A Rebel figure may interact with it to destroy it.'},
  },

  events = events,

  endings = {
    {id='core-destroyed', winner='rebel', when={on='interacted', match={target='data-core', side='rebel'}},
      text='The data core is destroyed: the Rebels win.',
      effects={{kind='credits', perHero=100}}},
    {id='production-continues', winner='imperial', when={any={{on='endOfRound', round=5}, {on='heroesWounded'}}},
      text='Round 5 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='rewardCard', card='Imperial Industry', to='imperial'}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'An Imperial weapons plant has made a breakthrough, and its data core holds the designs. The heroes must break in and destroy it before production starts.',
    rebelWin = 'The data core is wrecked and the new weapons will be a long time coming.',
    imperialWin = 'The plant holds, and its new weapons roll out to the Imperial front.',
  },
}

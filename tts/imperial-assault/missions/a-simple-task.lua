-- A Simple Task, a grey side mission of the Core campaign, in Buddy's mission format (missions/FORMAT.md).
-- Drafted on 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 17). In our
-- own words: numbers, ids and squares only, no wording from the book. Squares are on the mission's grid,
-- maps/a-simple-task.lua.
IAMissions = IAMissions or {}

-- Each terminal opens the door closest to it. Counted on the grid with the doors open: the Hangar terminal is 2 steps
-- from the Hangar door, the north-east terminal 1 from the north-east door. The pool terminal is 3 steps from either
-- door if diagonal steps count (4 to the Hangar door and 5 to the north-east door orthogonally), so it is named here
-- as the Hangar door's: the north-east door is already open by the time a hero reaches it, and without it the
-- Hangar, and the formula, could not be reached. (sure: medium on that one pairing)
local OPENS = {
  ['terminal-hangar'] = 'hangar-door',
  ['terminal-north-east'] = 'north-east-door',
  ['terminal-pool'] = 'hangar-door',
}
local TERMINALS = {'terminal-hangar', 'terminal-north-east', 'terminal-pool'}

local events = {
  {id='lightly-guarded', when={on='doorOpened'},
    text='The first time any door opens, the reserves arrive in the Command Room.',
    effects={
      {kind='deploy', group='officer', to={area='command-room'}, text='The reserved Imperial Officer deploys in the Command Room.'},
      {kind='deploy', group='stormtrooper', to={area='command-room'}, text='The reserved Stormtroopers deploy in the Command Room.'},
    }},
  {id='too-quiet', when={on='doorOpened', door='hangar-door'},
    text='The first time the Hangar door opens, the heroes find the Hangar oddly quiet. Story only.',
    effects={}},
  {id='sound-the-alarms', when={on='tokenTaken', match={token='formula', side='rebel'}},
    text='The first time a hero picks up the formula, the base goes on alert.',
    effects={
      {kind='closeAllDoors', text='Every door shuts.'},
      {kind='threat', amount={threatLevel=2}},
      {kind='activatePoint', point='red-west'}, {kind='activatePoint', point='red-east'},
    }},
}
for _,id in ipairs(TERMINALS) do
  events[#events+1] = {id='open-from-'..id, repeating=true,
    when={on='interacted', match={target=id, result='pass'}},
    text='A hero at a terminal opens the door closest to it.',
    effects={{kind='openDoor', door=OPENS[id]}}}
end

IAMissions['a-simple-task'] = {
  id = 'a-simple-task', name = 'A Simple Task', campaign = 'core', kind = 'side mission (grey)',
  trust = 'drafted', sure = 'high',
  source = 'Core Campaign Guide page 17 (The User\'s copy), read 12 November 2026',
  opens = OPENS,            -- which door each terminal opens (see the note at the top)

  map = {
    grid = 'a-simple-task',
    areas = {'hangar', 'command-room'},
    objects = {
      {id='terminal-hangar', kind='terminal', at='3,4'},
      {id='terminal-north-east', kind='terminal', at='12,5'},
      {id='terminal-pool', kind='terminal', at='8,8'},
      {id='hangar-door', kind='door', at={'4,6 S', '5,6 S'}, locked='all', leadsTo='hangar'},
      {id='north-east-door', kind='door', at={'10,4 E', '10,5 E'}, locked='all'},
      {id='crate-1', kind='crate', at='2,1'}, {id='crate-2', kind='crate', at='8,3'},
      {id='crate-3', kind='crate', at='8,6'}, {id='crate-4', kind='crate', at='14,13'},
    },
    points = {
      {id='entrance', kind='entrance', at='6,14'},
      {id='green-north-east', kind='deployment', colour='green', at='13,4'},
      {id='green-east', kind='deployment', colour='green', at='15,11'},
      {id='green-west', kind='deployment', colour='green', at='6,12'},
      {id='red-west', kind='deployment', colour='red', at='1,3', active=false},
      {id='red-east', kind='deployment', colour='red', at='8,4', active=false},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- a default for tests; in a campaign the log's current threat level is used
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    initial = {'stormtrooper', 'trandoshanElite'},
    reserved = {'officer', 'stormtrooper'},
    open = 3,
    positions = {
      stormtrooper = {'11,6', '13,5', '13,6'},
      trandoshanElite = {'12,10', '12,12'},
    },
  },

  tokens = {
    {id='formula', kind='objective', colour='neutral', side='neutral', at='5,3'},
  },

  rules = {
    {id='doors-locked', kind='locked', to='all', doors='all', allow={['hangar-door']=false, ['north-east-door']=false},
      text='Every door is locked.'},
    {id='terminals', kind='interact', target='terminal', by='hero', test={attributes={'tech', 'strength'}, successes=1},
      opens=OPENS,
      text='A hero may interact with a terminal, testing Tech or Strength, to open the door closest to it.'},
    {id='formula', kind='carry', tokens={'formula'}, by='hero',
      text='The neutral mission token is the formula. A hero may pick it up.'},
    {id='escape-with-formula', kind='escape', via='entrance', by='hero', carrying='formula',
      text='A hero carrying the formula may leave the map through the entrance.'},
  },

  events = events,

  -- Only a hero carrying the formula may leave the map (rule escape-with-formula), so any Rebel escape is with it.
  endings = {
    {id='formula-stolen', winner='rebel', when={on='escaped', match={side='rebel'}},
      text='A hero leaves with the formula: the Rebels win.',
      effects={{kind='rewardCard', card='Adrenal Implant', to='rebel', choice='rebel',
        text='The Rebels choose one hero to take the Adrenal Implant reward card.'}}},
    {id='heroes-wounded', winner='imperial', when={on='heroesWounded'},
      text='Every hero is wounded: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'The heroes are to lift a formula from an Imperial hangar. It sounds simple, and the guards seem few.',
    rebelWin = 'The heroes get away with the formula.',
    imperialWin = 'The alarm brings the garrison down on the heroes and the formula stays behind.',
  },
}

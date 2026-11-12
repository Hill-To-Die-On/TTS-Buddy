-- Indebted, a red side mission of the Core Set campaign, in Buddy's mission format (missions/FORMAT.md). Drafted on
-- 12 November 2026 from the mission entry in The User's copy of the Core Campaign Guide (page 9), the library's reading
-- notes (mission-reads\indebted.md) and the FAQ, which corrects the pulse cannons: each fires at a Rebel figure (any
-- Rebel-side figure, allies too), not only at a hero. In our own words: numbers, ids and squares only, no wording from
-- the book. Squares are on the mission's grid, maps/indebted.lua.
local cannons = {{id='cannon-yellow', flag='yellow-off', name='yellow'}, {id='cannon-red', flag='red-off', name='red'},
  {id='cannon-green', flag='green-off', name='green'}}

-- Each cannon still in play fires at the end of the round: one red and one yellow die, or two red dice once Divert
-- Power has happened.
-- The damage is the damage rolled; Gaarkhan becomes Focused only if he is the one fired at (targetIs).
local function volleys()
  local out = {}
  for _,c in ipairs(cannons) do
    for _,diverted in ipairs({false, true}) do
      out[#out+1] = {kind='roll', cannon=c.id, dice=diverted and {'red', 'red'} or {'red', 'yellow'}, target='rebel',
        ['if']={all={{notFlag=c.flag}, diverted and {fired='divert-power'} or {notFired='divert-power'}}},
        text='The '..c.name..' cannon fires at a Rebel figure in its line of sight, chosen by the Imperial player, rolling '..(diverted and 'two red dice.' or 'one red and one yellow die.'),
        effects={{kind='damage', amount={rolled='damage'}, target='the chosen Rebel figure', text='That figure suffers damage equal to the damage rolled.'},
          {kind='condition', condition='focused', targetIs='gaarkhan', text='If it is Gaarkhan, he also becomes Focused.'}}}
    end
  end
  return out
end

local events = {}
for n=1,3 do
  events[#events+1] = {id='terminal-'..n..'-disabled', when={on='interacted', match={target='terminal-'..n, result='pass'}},
    text='A hero disables terminal '..n..' and claims it.',
    effects={{kind='addCounter', counter='terminals', by=1}, {kind='removeToken', token='terminal-'..n}}}
end
events[#events+1] = {id='cell-opens', when={state={counter='terminals', atLeast=3}},
  text='All three terminals are disabled: the cell door opens.',
  effects={{kind='disableRule', rule='door-locked'}, {kind='openDoor', door='cell-door'}}}
events[#events+1] = {id='prison-guards', when={state={doorOpen='cell-door'}},
  text='The cell door opens: the Prison Guards.',
  effects={{kind='deploy', group='eweb', to={point='yellow'}, text='The reserved E-Web Engineer deploys at the yellow point.'}}}
for _,c in ipairs(cannons) do
  -- A failed attempt leaves its successes by the cannon as strain; they count towards the next (Rules Reference).
  events[#events+1] = {id=c.id..'-strain', when={on='interacted', match={target=c.id, result='fail'}}, repeating=true,
    text='A failed attempt on the '..c.name..' pulse cannon leaves strain by it.',
    effects={{kind='addCounter', counter='strain-'..c.name, by={fact='successes'}}}}
  events[#events+1] = {id=c.id..'-disabled', when={any={{on='interacted', match={target=c.id, result='pass'}}, {state={counter='strain-'..c.name, atLeast=2}}}},
    text='A hero disables the '..c.name..' pulse cannon, which is discarded.',
    effects={{kind='setFlag', flag=c.flag}, {kind='removeToken', token=c.id}, {kind='addCounter', counter='cannons', by=1}}}
end
events[#events+1] = {id='divert-power', when={state={counter='cannons', atLeast=2}},
  text='Two pulse cannons are disabled: Divert Power.',
  effects={{kind='threat', amount={threatLevel=1}, text='The Imperial player gains threat equal to the threat level.'},
    {kind='enableRule', rule='diverted'}}}
events[#events+1] = {id='cannons-fire', when={on='endOfRound'}, repeating=true,
  text='End of the round: every pulse cannon still in play fires.', effects=volleys()}

IAMissions = IAMissions or {}
IAMissions.indebted = {
  id = 'indebted', name = 'Indebted', campaign = 'core', kind = 'side mission (red, Gaarkhan)',
  trust = 'drafted', sure = 'medium',
  source = 'Core Campaign Guide page 9 (The User\'s copy), read 12 November 2026, with the FAQ\'s correction to the pulse cannons; hero and reward checked on the side mission card',

  map = {
    grid = 'indebted',  -- IAMap.maps.indebted; no IAMapPlacement for it yet
    areas = {'cell'},
    objects = {
      {id='terminal-1', kind='terminal', at='3,5'},
      {id='terminal-2', kind='terminal', at='16,3'},
      {id='terminal-3', kind='terminal', at='10,15'},
      {id='cell-door', kind='door', at={'15,5 S', '16,5 S'}, locked='all', leadsTo='cell'},
      {id='crate-1', kind='crate', at='1,3'}, {id='crate-2', kind='crate', at='1,4'},
      {id='crate-3', kind='crate', at='11,8'}, {id='crate-4', kind='crate', at='8,13'},
    },
    points = {
      {id='entrance', kind='entrance', at='16,10'},
      {id='yellow', kind='deployment', colour='yellow', at='12,2'},
      {id='green-1', kind='deployment', colour='green', at='5,5'},
      {id='green-2', kind='deployment', colour='green', at='8,12'},
    },
  },

  setup = {
    threat = 0, round = 1,
    threatLevel = 2,          -- the earliest side-mission slot's; in play the campaign log gives it
    threatGain = {threatLevel=2}, optionalDeployment = true,
    heroes = 'entrance',
    requiredHeroes = {'gaarkhan'},
    initial = {'nexu', 'stormtrooperElite'},
    reserved = {'eweb'},      -- the Prison Guards
    open = 3,
    positions = {             -- where the mission map shows the initial groups
      nexu = {'8,4'},         -- the guide's round token covers 8,4 to 9,5; the Nexu's 2 by 1 base from 8,4
      stormtrooperElite = {'8,7', '9,7', '9,10'},
    },
  },

  counters = {terminals=0, cannons=0, ['strain-yellow']=0, ['strain-red']=0, ['strain-green']=0},
  flags = {['yellow-off']=false, ['red-off']=false, ['green-off']=false},

  tokens = {
    {id='cannon-yellow', kind='pulse-cannon', colour='yellow', side='imperial', at='5,3'},
    {id='cannon-red', kind='pulse-cannon', colour='red', side='imperial', at='14,3'},
    {id='cannon-green', kind='pulse-cannon', colour='green', side='imperial', at='9,13'},
    {id='shortatha', kind='captive', colour='red', side='rebel', at='15,7'},
  },

  rules = {
    {id='door-locked', kind='locked', to='all', doors={'cell-door'}, allow={['cell-door']=false},
      text='The cell door is locked. It opens when all three terminals are disabled.'},
    {id='disable-terminal', kind='interact', target='terminal', by='hero', test={attributes={'tech', 'strength'}, successes=1},
      text='A hero may interact with a terminal, testing Tech or Strength, to disable it and claim it.'},
    -- The FAQ's correction: the target is any Rebel figure in the cannon's line of sight, not only a hero.
    {id='pulse-cannons', targets='rebel', dice={'red', 'yellow'}, focus='gaarkhan',
      text='The Imperial mission tokens are pulse cannons. At the end of each round each one fires: the Imperial player picks a Rebel figure in its line of sight and rolls one red and one yellow die; the figure suffers the damage rolled, and Gaarkhan also becomes Focused.'},
    -- Report a failed attempt with its successes; the tracker keeps them (strain-<colour>) towards the next.
    {id='disable-cannon', kind='interact', target={'cannon-yellow', 'cannon-red', 'cannon-green'}, by='hero',
      test={attributes={'strength'}, successes=2},
      text='A hero may interact with a pulse cannon, needing two Strength successes, to disable and discard it. A failed attempt leaves a strain token by the cannon for each success, and the next attempt counts them.'},
    {id='diverted', active=false, text='After Divert Power, the last pulse cannon rolls two red dice when it fires.'},
    {id='rescue', kind='interact', target='shortatha', by='hero',
      text='The Rebel mission token is Shortatha. A hero may interact with him to rescue him.'},
  },

  events = events,

  endings = {
    {id='shortatha-rescued', winner='rebel', when={on='interacted', match={target='shortatha'}},
      text='Shortatha is rescued: the Rebels win.',
      effects={{kind='rewardCard', card='Life Debt', hero='gaarkhan'}}},
    {id='held-out', winner='imperial', when={any={{on='endOfRound', round=6}, {on='heroesWounded'}}},
      text='Round 6 ends, or every hero is wounded: the Empire wins.',
      effects={{kind='influence', amount=2}}},
  },

  rewards = {{kind='xp', each=1}, {kind='credits', perHero=100}, {kind='influence', amount=1}},

  story = {
    intro = 'Gaarkhan leads the heroes to a guarded prison camp where a fellow Wookiee, Shortatha, is held. Sentry guns cover the yard, and the cell will not open while its terminals run.',
    rebelWin = 'Freed from his chains, Shortatha storms the guards, and Gaarkhan follows him, letting the other prisoners loose as they go.',
    imperialWin = 'The defences hold, and the heroes must fall back to their shuttle with Shortatha still in his cell.',
  },
}

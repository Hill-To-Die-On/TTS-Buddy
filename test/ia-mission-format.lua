-- Imperial Assault missions: every part of the mission format the Core missions need (missions/FORMAT.md), each on a
-- small made-up mission: repeating events, matched and counted facts, damage totals, counters, flags, tokens, doors,
-- points, rules switched on and off, forced events, choices used once, endings that tie, scored endings, amounts
-- scaled by threat level or counters, and the checker's refusals.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
local M, T = IAMission, IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function copy(t) if type(t)~='table' then return t end local o = {} for k,v in pairs(t) do o[k] = copy(v) end return o end
local function ids(list) local o = {} for i,x in ipairs(list or {}) do o[i] = x.id end return table.concat(o, ' ') end
local function kinds(list) local o = {} for i,x in ipairs(list or {}) do o[i] = x.kind end return table.concat(o, ' ') end

local base = {
  id='fixture', name='Fixture', trust='drafted', source='made up for the tests', story={intro='A test.'},
  map={objects={{id='door-a', kind='door'}, {id='door-b', kind='door'}, {id='terminal-1', kind='terminal', at='2,2'}},
    points={{id='green', kind='deployment'}, {id='red', kind='deployment', active=false}}},
  setup={threat=0, round=1, threatLevel=3, heroes='entrance', initial={'stormtrooper'}, reserved={'officer', 'vader'}, open=2,
    threatGain={threatLevel=2}, optionalDeployment=true, requiredHeroes={'diala'}, allies={allowed=false}},
  counters={caches=0, claimed=0}, flags={alarm=false},
  tokens={{id='tok-red', kind='mission', colour='red', side='imperial'}, {id='tok-blue', kind='mission', colour='blue', side='imperial'},
    {id='secret', kind='mission', colour='yellow', side='neutral', facedown=true}},
  figures={{id='szark', name='Szark', unit='trandoshan', side='imperial', mods={health={threatLevel=2}, accuracy=2}}},
  rules={{id='terminals-attackable', kind='attackable', target='terminal-1', by='rebel', health=4, defence={'black'}, text='Rebels may attack the terminal.'}, {id='artillery', text='Artillery fires.', active=false}},
  events={
    {id='patrol', text='Every end of round from round 2, a patrol.', when={on='endOfRound', fromRound=2}, repeating=true, limit=3,
      effects={{kind='threat', amount={threatLevel=1}}}},
    {id='alarm', text='A hero fails at the terminal.', when={on='interacted', match={target='terminal-1', result='fail'}},
      effects={{kind='setFlag', flag='alarm'}, {kind='activatePoint', point='red'}, {kind='enableRule', rule='artillery'}}},
    {id='cache-hit', text='A cache falls.', when={on='destroyed', match={kind='cache'}}, repeating=true,
      effects={{kind='addCounter', counter='caches', by=1}}},
    {id='halfway', text='Three caches gone.', when={state={counter='caches', atLeast=3}},
      effects={{kind='trigger', event='reinforce'}, {kind='flipTokens', colour='red', to='rebel'}}},
    {id='reinforce', text='The officer arrives.', when={on='doorOpened', door='door-b'},
      effects={{kind='deploy', group='officer', to={point='green'}}}},
    {id='lockdown', text='The Empire responds.', when={on='doorOpened', door='door-a'},
      effects={{kind='choose', by='imperial', once=true, options={
        {id='seal', text='Seal the doors.', effects={{kind='closeAllDoors', locked='rebel'}}},
        {id='surge', text='More threat.', effects={{kind='threat', amount=4}}},
        {id='hunt', text='Szark hunts.', effects={{kind='deploy', figure='szark', to={point='green'}}}}}}}},
    {id='reveal', text='The secret token is revealed.', when={on='tokenRevealed', match={token='secret'}},
      effects={{kind='revealToken', token='secret'}, {kind='endMission', ending='rebels'}}},
    {id='dark-lord', text='Vader arrives.', when={on='endOfRound', rounds={6}}, effects={{kind='deploy', group='vader', to={point='red'}}}},
  },
  endings={
    {id='rebels', winner='rebel', text='Two troopers escape.', when={on='escaped', match={unit='rebelTrooper'}, count=2},
      effects={{kind='missionCard', card='Next'}, {kind='credits', perHero=100, ['if']={roundAtMost=4}}}},
    {id='vader-down', winner='rebel', text='Vader beaten.', when={on='damaged', match={named='vader'}, total={threatLevel=2}},
      effects={{kind='rewardCard', card='Shu Yen', hero='diala'}}},
    {id='caches', winner='imperial', text='Five caches gone.', when={state={counter='caches', atLeast=5}}, effects={{kind='influence', amount=2}}},
    {id='time', winner='imperial', text='Round 8 ends.', when={on='endOfRound', round=8}, effects={{kind='influence', amount=1}}},
    {id='held', winner='rebel', text='Held to round 8.', when={on='endOfRound', round=8, ['if']={flag='alarm'}}, effects={}},
  },
  rewards={{kind='xp', each=1}, {kind='credits', amount={counter='claimed', per=3, times=100}}},
}

do -- the fixture is a sound mission; mission figures may use units the tactics session has yet to add
  eq(M.validate(base, T.UNITS), nil)
  eq(M.unitIds(T.UNITS).trandoshan, true, 'the Core roster is all in IATactics.UNITS'); eq(M.unitIds(T.UNITS).stormtrooper, true)
end

do -- the checker's refusals
  local function bad(change, label) local b = copy(base); change(b); yes(M.validate(b, T.UNITS), label) end
  bad(function(b) b.events[1].when = {on='endOfRound', match={colour='red'}} end, 'a fact field that does not exist')
  bad(function(b) b.events[2].effects[1] = {kind='setFlag', flag='nonesuch'} end, 'a flag that is not declared')
  bad(function(b) b.events[3].effects[1] = {kind='addCounter', counter='nonesuch', by=1} end, 'a counter that is not declared')
  bad(function(b) b.events[4].when = {state={weather='rain'}} end, 'an unknown predicate')
  bad(function(b) b.events[4].effects[1] = {kind='trigger', event='nonesuch'} end, 'a forced event that does not exist')
  bad(function(b) b.events[2].effects[2] = {kind='activatePoint', point='purple'} end, 'a point that does not exist')
  bad(function(b) b.events[2].effects[3] = {kind='enableRule', rule='nonesuch'} end, 'a rule that does not exist')
  bad(function(b) b.events[7].effects[1] = {kind='revealToken', token='nonesuch'} end, 'a token that does not exist')
  bad(function(b) b.events[6].effects[1].options[3].effects[1].figure = 'nobody' end, 'a mission figure that does not exist')
  bad(function(b) b.events[1].effects[1] = {kind='threat'} end, 'an effect missing a field')
  bad(function(b) b.events[1].effects[1].amount = 'lots' end, 'an amount that is not a number')
  bad(function(b) b.figures[1].unit = 'rancor' end, 'a mission figure of an unknown unit')
  bad(function(b) b.endings[1].when = {on='escaped', door='door-z'} end, 'a door that does not exist')
  bad(function(b) b.events[2].effects[1]['if'] = {fired='nonesuch'} end, 'an if on an event that does not exist')
  bad(function(b) b.rules[1].kind = 'teleporter' end, 'an unknown kind of rule')
  bad(function(b) b.rules[1].health = nil end, 'a rule missing a field')
end

do -- repeating events with a limit, from a round on; rounds named in a list
  local ms = M.new(base)
  eq(#M.notify(ms, {on='endOfRound', round=1}).events, 0, 'not before round 2')
  eq(ids(M.notify(ms, {on='endOfRound', round=2}).events), 'patrol')
  local out = M.notify(ms, {on='endOfRound', round=3}); eq(ids(out.events), 'patrol')
  eq(out.events[1].effects[1].amount.threatLevel, 1, 'amounts are handed back as written'); eq(M.amount(ms, out.events[1].effects[1].amount), 3, 'and worked out for this play')
  eq(ids(M.notify(ms, {on='endOfRound', round=4}).events), 'patrol')
  eq(ids(M.notify(ms, {on='endOfRound', round=5}).events), '', 'three times at most')
  eq(ids(M.notify(ms, {on='endOfRound', round=6}).events), 'dark-lord', 'a round named in a list')
end

do -- matched facts, flags, points and rules switched on
  local ms = M.new(base)
  eq(ids(M.notify(ms, {on='interacted', target='terminal-1', result='pass', round=1}).events), '', 'a pass is not a fail')
  eq(ids(M.notify(ms, {on='interacted', target='terminal-1', result='fail', round=1}).events), 'alarm')
  yes(ms.flags.alarm); yes(ms.points.red, 'the red point is active now'); yes(ms.rules.artillery, 'and the artillery rule is on')
  yes(M.holds(ms, {flag='alarm'})); no(M.holds(ms, {notFlag='alarm'}))
  eq(ids(M.notify(ms, {on='interacted', target='terminal-1', result='fail', round=2}).events), '', 'only once')
end

do -- counters, state events, forced events, flipped tokens, and a counter ending
  local ms = M.new(base)
  M.notify(ms, {on='destroyed', object='c1', kind='cache', round=1})
  M.notify(ms, {on='destroyed', object='c2', kind='cache', round=1})
  local out = M.notify(ms, {on='destroyed', object='c3', kind='cache', round=2})
  eq(ids(out.events), 'cache-hit halfway reinforce', 'the third cache fires halfway, which forces the reinforcements')
  eq(ms.counters.caches, 3); eq(ms.tokens['tok-red'].side, 'rebel', 'red tokens flipped'); eq(ms.tokens['tok-blue'].side, 'imperial')
  yes(M.holds(ms, {tokenSide='tok-red', side='rebel'}))
  eq(ids(M.notify(ms, {on='doorOpened', door='door-b', round=2}).events), '', 'the reinforcements came already')
  M.notify(ms, {on='destroyed', object='c4', kind='cache', round=3})
  out = M.notify(ms, {on='destroyed', object='c5', kind='cache', round=3})
  eq(out.ending.id, 'caches'); eq(out.ending.winner, 'imperial'); eq(kinds(out.ending.effects), 'influence')
  eq(kinds(out.ending.rewards), 'xp credits', 'the rewards for either side come with the ending')
end

do -- a choice whose options are each used once; choosing applies the option's state effects
  local ms = M.new(base)
  local out = M.notify(ms, {on='doorOpened', door='door-a', round=2})
  eq(#out.choices, 1); local c = out.choices[1]; eq(c.by, 'imperial'); eq(ids(c.options), 'seal surge hunt')
  local got = M.choose(ms, c.ref, 'seal'); eq(kinds(got.effects), 'closeAllDoors')
  eq(ms.doors['door-a'].open, false); eq(ms.doors['door-b'].locked, 'rebel', 'every door shut and locked to Rebels')
  no(M.choose(ms, c.ref, 'surge'), 'a choice is made once')
  -- the same event cannot fire again, but a once-only option stays used for any later firing of the same choice
  yes(ms.chosen['lockdown:1'].seal)
end

do -- cumulative damage to a villain, worked out with the threat level; conditional rewards
  local ms = M.new(base) -- threat level 3: Vader falls after 6 damage in all
  eq(M.notify(ms, {on='damaged', named='vader', amount=4, round=6}).ending, nil)
  local out = M.notify(ms, {on='damaged', named='vader', amount=3, round=6})
  eq(out.ending.id, 'vader-down'); eq(out.ending.effects[1].hero, 'diala')
  ms = M.new(base)
  M.notify(ms, {on='escaped', unit='rebelTrooper', round=3})
  out = M.notify(ms, {on='escaped', unit='rebelTrooper', round=4})
  eq(out.ending.id, 'rebels'); eq(kinds(out.ending.effects), 'missionCard credits', 'escaping by round 4 earns the credits')
  ms = M.new(base)
  M.notify(ms, {on='escaped', unit='rebelTrooper', round=3})
  out = M.notify(ms, {on='escaped', unit='rebelTrooper', round=5})
  eq(kinds(out.ending.effects), 'missionCard', 'too late for the credits')
  ms.counters.claimed = 7; eq(M.amount(ms, {counter='claimed', per=3, times=100}), 200, '100 for every three claimed')
  eq(M.amount(ms, {counter='claimed', of=12, per=3, times=1}), 1, 'one for every three of the twelve left')
end

do -- two endings at once: the tie-breaker picks
  local ms = M.new(base)
  M.notify(ms, {on='interacted', target='terminal-1', result='fail', round=1})
  local out = M.notify(ms, {on='endOfRound', round=8})
  eq(out.ending, nil); eq(out.tie.by, 'imperial'); eq(table.concat(out.tie.endings, ' '), 'time held')
  local fin = M.endWith(ms, 'time'); eq(fin.ending.winner, 'imperial'); yes(ms.over)
  no(M.endWith(ms, 'held'), 'decided once')
end

do -- an event that ends the mission at once
  local ms = M.new(base)
  local out = M.notify(ms, {on='tokenRevealed', token='secret', round=2})
  eq(out.ending.id, 'rebels'); yes(ms.tokens.secret.revealed)
end

do -- a scored mission ends without a winner
  local s = copy(base); s.scored = true
  table.remove(s.events, 7) -- the reveal event ends the mission as the Rebels' ending, which this copy drops
  s.endings = {{id='over', winner='none', text='Round 8 ends.', when={on='endOfRound', round=8}, effects={}}}
  eq(M.validate(s, T.UNITS), nil, 'a scored mission needs no ending for each side')
  s.scored = nil; yes(M.validate(s, T.UNITS), 'but an ordinary one does')
end

do -- several groups of one unit start on the map; amounts by the number of heroes; endings count as fired;
   -- doors opened, closed or destroyed at the table are tracked; a mission figure needs a unit or its own numbers
  local g = copy(base); g.setup.initial = {'stormtrooper', 'stormtrooper'}
  g.setup.positions = {stormtrooper={{'1,1', '2,1', '3,1'}, {'1,2', '2,2', '3,2'}}}
  eq(M.validate(g, T.UNITS), nil, 'two Stormtrooper groups')
  eq(#M.positionGroups(g.setup.positions.stormtrooper), 2); eq(#M.positionGroups({'1,1'}), 1, 'one group written plainly')
  g.setup.positions.stormtrooper[2] = {'1,2', '2,2'}; yes(M.validate(g, T.UNITS), 'each group needs a square for each figure')
  g.setup.positions.stormtrooper = {{'1,1', '2,1', '3,1'}, {'1,2', '2,2', '3,2'}, {'1,3', '2,3', '3,3'}}
  yes(M.validate(g, T.UNITS), 'no more groups than the initial list has')
  local h = copy(base); h.counters.items = {heroes=1}
  eq(M.validate(h, T.UNITS), nil); eq(M.new(h, {heroes=3}).counters.items, 3, 'one for each hero')
  eq(M.amount(M.new(h, {heroes=2}), {heroes=2, plus=1}), 5)
  local ms = M.new(base)
  M.notify(ms, {on='doorOpened', door='door-b', round=1}); yes(ms.doors['door-b'].open, 'a door opened at the table')
  yes(M.holds(ms, {doorOpen='door-b'}))
  M.notify(ms, {on='doorClosed', door='door-b', round=1}); no(ms.doors['door-b'].open, 'and closed again')
  M.notify(ms, {on='destroyed', object='door-b', round=2}); yes(ms.doors['door-b'].open, 'a destroyed door counts as opened')
  ms = M.new(base)
  M.notify(ms, {on='escaped', unit='rebelTrooper', round=1}); M.notify(ms, {on='escaped', unit='rebelTrooper', round=2})
  yes(M.holds(ms, {fired='rebels'}), 'the ending that happened counts as fired'); no(M.holds(ms, {fired='time'}))
  local f = copy(base); f.figures[1].unit = nil
  yes(M.validate(f, T.UNITS), 'a mission figure with neither a unit nor numbers')
  f.figures[1].stats = {health=8, speed=2, defence={'white'}}; eq(M.validate(f, T.UNITS), nil, 'its own numbers will do')
end

do -- the facts added for the side missions, and amounts taken from the fact or from a roll
  local f = copy(base)
  f.counters.strength = 0
  f.events = {
    {id='push', text='Successes on the cannon add up.', when={on='interacted', match={target='terminal-1'}}, repeating=true,
      effects={{kind='addCounter', counter='strength', by={fact='successes'}}}},
    {id='szark-acts', text='Szark activates.', when={on='activationStarted', match={named='szark'}}, repeating=true,
      effects={{kind='heal', amount={threatLevel=1}, target='szark'}}},
    {id='door-burns', text='A door attack resolves.', when={on='doorAttacked', door='door-a'}, repeating=true,
      effects={{kind='damage', amount=2, target='attacker'}}},
    {id='blast', text='A blast.', when={on='endOfRound', round=1},
      effects={{kind='roll', dice={'red', 'red'}, effects={{kind='damage', amount={rolled='damage'}, within=2}}}}},
  }
  f.endings[3] = {id='caches', winner='imperial', text='Every Rebel figure gone.', when={on='allDefeated', match={side='rebel'}}, effects={}}
  eq(M.validate(f, T.UNITS), nil)
  local ms = M.new(f)
  M.notify(ms, {on='interacted', target='terminal-1', successes=1, round=1})
  M.notify(ms, {on='interacted', target='terminal-1', successes=2, round=2}); eq(ms.counters.strength, 3, 'successes add up from the facts')
  eq(ids(M.notify(ms, {on='activationStarted', named='szark', round=2}).events), 'szark-acts')
  eq(ids(M.notify(ms, {on='doorAttacked', door='door-a', round=2}).events), 'door-burns')
  local roll = f.events[4].effects[1].effects[1]
  eq(M.amount(ms, roll.amount, {rolled={damage=3}}), 3, 'damage equal to the damage rolled, worked out once rolled')
  eq(M.amount(ms, roll.amount), nil, 'and unknown before')
  eq(M.notify(ms, {on='allDefeated', side='rebel', round=3}).ending.id, 'caches')
end

do -- a counter held to a range; doors destroyed stay gone unless an effect restores them
  local f = copy(base)
  f.counters.claimed = {start=0, max=12}
  f.events = {{id='claim', text='Claim tokens.', when={on='endOfRound'}, repeating=true, effects={{kind='addCounter', counter='claimed', by=5}}},
    {id='shut', text='Shut the doors.', when={on='doorClosed', door='door-a'}, effects={{kind='closeAllDoors'}}},
    {id='rebuild', text='Rebuild them.', when={on='doorClosed', door='door-b'}, effects={{kind='closeAllDoors', restore=true}}}}
  eq(M.validate(f, T.UNITS), nil)
  local ms = M.new(f)
  for r=1,3 do M.notify(ms, {on='endOfRound', round=r}) end
  eq(ms.counters.claimed, 12, 'never past the twelve in the supply')
  M.notify(ms, {on='destroyed', object='door-b', round=3}); yes(ms.doors['door-b'].destroyed)
  M.notify(ms, {on='doorClosed', door='door-a', round=3})
  yes(ms.doors['door-b'].open, 'a destroyed door stays gone when the doors shut')
  M.notify(ms, {on='doorClosed', door='door-b', round=4})
  no(ms.doors['door-b'].open, 'and comes back when the effect restores it'); no(ms.doors['door-b'].destroyed)
end

do -- setup: effects, tokens dealt over marked spaces or under figures, heroes and mission figures starting apart
  local grid = {id='fixture-grid', how='test', sure='high', trust='drafted',
    rows={'......', '......', '......', '......'}, points={{kind='entrance', at='1,1'}, {kind='deployment', id='green', at='6,4'}, {kind='deployment', id='red', at='6,1'}},
    areas={garage={'5,3', '6,3', '5,4', '6,4'}}}
  local f = copy(base)
  f.map.grid = 'fixture-grid'; f.map.objects = {}
  f.map.points = {{id='green', kind='deployment', at='6,4'}, {id='red', kind='deployment', at='6,1', active=false}}
  f.tokens = {{id='tok-red', kind='mission', colour='red', side='neutral', facedown=true}, {id='tok-blue', kind='mission', colour='blue', side='neutral', facedown=true},
    {id='secret', kind='mission', colour='yellow', side='neutral', facedown=true}, {id='decoy', kind='mission', colour='red', side='neutral', facedown=true}}
  f.events = {}; f.rules = {}
  f.endings = {{id='a', winner='rebel', text='A.', when={on='endOfRound', round=9}, effects={}}, {id='b', winner='imperial', text='B.', when={on='heroesWounded'}, effects={}}}
  f.figures = {{id='luke', name='Luke Skywalker', unit='fenn', side='rebel', at='2,2', start=true}}
  f.setup.heroStarts = {jyn='3,3'}
  f.setup.deal = {{tokens={'tok-red', 'tok-blue'}, spaces={'4,1', '4,2'}, random=true}, {tokens={'secret', 'decoy'}, under={'stormtrooper', 'officer'}, by='imperial'}}
  f.setup.effects = {{kind='deploy', group='officer', to={point='green'}}, {kind='activatePoint', point='red'}}
  eq(M.validate(f, T.UNITS, grid), nil, 'a sound setup')
  local ms = M.new(f)
  local out = M.start(ms, {random=function(n) return 1 end})
  eq(kinds(out.effects), 'deploy activatePoint'); yes(ms.points.red, 'setup effects apply to the state')
  eq(out.dealt['tok-red'], '4,2'); eq(out.dealt['tok-blue'], '4,1', 'dealt at random (here, shuffled by the script)')
  eq(ms.tokens['tok-red'].at, '4,2'); yes(ms.tokens.secret.holder and ms.tokens.decoy.holder, 'each hidden token has a holder')
  local function bad(change, label) local b = copy(f); change(b); yes(M.validate(b, T.UNITS, grid), label) end
  bad(function(b) b.setup.deal[1].spaces = {'4,1'} end, 'a token for every space')
  bad(function(b) b.setup.deal[1].tokens = {'tok-red', 'nonesuch'} end, 'a dealt token that does not exist')
  bad(function(b) b.setup.deal[1].spaces = {'4,1', '9,9'} end, 'a space off the grid')
  bad(function(b) b.setup.heroStarts.jyn = '9,9' end, 'a hero starting off the grid')
  bad(function(b) b.figures[1].at = '9,9' end, 'a mission figure starting off the grid')
  bad(function(b) b.setup.effects[1] = {kind='deploy', group='atst', to={point='green'}} end, 'a setup deploy of a group that is not reserved')
  bad(function(b) b.setup.effects[1].to = {each=true, point='green'} end, 'each needs a list of points')
end

do -- figures predicates read the tactics state: who is near whom, how many stand in an area, healthy or not
  local grid = {id='yard-grid', how='test', sure='high', trust='drafted',
    rows={'........', '........', '........', '........'}, points={{kind='entrance', at='1,1'}, {kind='terminal', id='terminal-1', at='8,4'}},
    areas={garage={'6,1', '7,1', '8,1', '6,2', '7,2', '8,2'}}}
  local f = copy(base)
  f.map.grid = 'yard-grid'; f.map.objects = {{id='terminal-1', kind='terminal', at='8,4'}}
  f.map.points = {}
  f.events = {{id='close-to-fenn', text='The carrier is near Fenn.', when={on='tokenTaken', ['if']={any={{figures={self=true, near={target='fenn', spaces=3}}}, {figures={self=true, figure='fenn'}}}}}, effects={}}}
  f.rules = {{id='disable', kind='interact', target='terminal-1', by='imperial', unless={figures={side='rebel', healthy=true, near={target='target', spaces=2}}}, text='Unless a healthy Rebel is near.'}}
  f.endings = {{id='garage-clear', winner='rebel', text='Few Imperials in the garage.', when={on='escaped', ['if']={figures={side='imperial', area='garage'}, atMost=2}}, effects={}},
    {id='b', winner='imperial', text='B.', when={on='heroesWounded'}, effects={}}}
  eq(M.validate(f, T.UNITS, grid), nil)
  local s = T.new{map=grid, figures={{id='fenn', side='rebel', unit='fenn', at={1,4}}, {id='gaarkhan', side='rebel', unit='gaarkhan', at={4,4}},
    {id='diala', side='rebel', unit='diala', at={7,4}}, {id='st-1', side='imperial', unit='stormtrooper', at={6,1}},
    {id='st-2', side='imperial', unit='stormtrooper', at={7,2}}, {id='st-3', side='imperial', unit='stormtrooper', at={8,2}}}}
  local ms = M.new(f, {grid=grid})
  eq(M.holds(ms, {figures={side='imperial'}}), false, 'nothing is known of the table until it is attached')
  M.attach(ms, s, grid)
  eq(M.countFigures(ms, {side='imperial', area='garage'}), 3); eq(M.countFigures(ms, {side='rebel', near={target='fenn', spaces=3}}), 2, 'Fenn and Gaarkhan')
  eq(ids(M.notify(ms, {on='tokenTaken', figure='gaarkhan', round=1}).events), 'close-to-fenn', 'Gaarkhan is within 3 of Fenn')
  local ms2 = M.new(f, {grid=grid}); M.attach(ms2, s, grid)
  eq(ids(M.notify(ms2, {on='tokenTaken', figure='diala', round=1}).events), '', 'Diala is not')
  eq(M.countFigures(ms, {side='rebel', healthy=true, near={target='terminal-1', spaces=2}}), 1, 'Diala guards the terminal')
  yes(M.holds(ms, f.rules[1].unless, {target='terminal-1'}), 'so the Imperial player may not disable it')
  s.figures.diala.wounded = true
  no(M.holds(ms, f.rules[1].unless, {target='terminal-1'}), 'a wounded hero does not count as healthy')
  eq(M.notify(ms, {on='escaped', figure='fenn', round=2}).ending, nil, 'three Imperials in the garage')
  s.figures['st-3'].alive = false
  eq(M.notify(ms, {on='escaped', figure='fenn', round=2}).ending.id, 'garage-clear', 'two is few enough')
end

do -- rule fields the side missions use are checked
  local function bad(change, label) local b = copy(base); change(b); yes(M.validate(b, T.UNITS), label) end
  local function good(change, label) local b = copy(base); change(b); eq(M.validate(b, T.UNITS), nil, label) end
  good(function(b) b.rules[3] = {id='esc', kind='escape', via='entrance', carrying='secret', text='Escape with it.'} end, 'carrying a token')
  bad(function(b) b.rules[3] = {id='esc', kind='escape', via='entrance', carrying='nonesuch', text='Escape with it.'} end, 'carrying a token that does not exist')
  good(function(b) b.rules[3] = {id='t', kind='interact', target='terminal-1', opens={['terminal-1']='door-a'}, text='Opens a door.'} end, 'a terminal that opens a door')
  bad(function(b) b.rules[3] = {id='t', kind='interact', target='terminal-1', opens='door-z', text='Opens a door.'} end, 'opening a door that does not exist')
  bad(function(b) b.rules[3] = {id='t', kind='interact', target='terminal-1', unless={weather='rain'}, text='Unless.'} end, 'an unless that is no predicate')
  good(function(b) b.rules[3] = {id='c', kind='attackable', target='cache', health=4, defencePer={side='rebel', die='black'}, text='Caches.'} end, 'defence per adjacent Rebel')
  bad(function(b) b.rules[3] = {id='c', kind='attackable', target='cache', health=4, defencePer={die='black', per='adjacent rebel'}, text='Caches.'} end, 'defencePer names the side, as the tactics read it')
  bad(function(b) b.rules[3] = {id='c', kind='attackable', target='cache', health=4, defencePer={side='rebel', die='purple'}, text='Caches.'} end, 'a defence die that does not exist')
  good(function(b) b.rules[3] = {id='d', kind='attackable', target='door-a', health=8, defence={}, block=5, text='Fixed block.'} end, 'a fixed block')
  good(function(b) b.rules[3] = {id='l', kind='locked', to='all', doors={'door-a'}, except={carrier='secret'}, allow={['door-a']={carrier='secret'}}, text='Keycard.'} end, 'the carrier of a token may pass')
  bad(function(b) b.rules[3] = {id='l', kind='locked', to='all', except={carrier='nonesuch'}, text='Keycard.'} end, 'a carrier of a token that does not exist')
  good(function(b) b.rules[3] = {id='l2', kind='locked', to='all', except='han', allow={['door-a']={figures={han=true}}}, text='Han only.'} end, 'one named figure may pass')
  bad(function(b) b.rules[3] = {id='l2', kind='locked', to='all', allow={['door-a']='han'}, text='Han only.'} end, 'a bare figure id, which the tactics do not read')
  good(function(b) b.rules[3] = {id='m', kind='modify', figure='han', bonus={target='door-a', surge=1}, text='A surge.'} end, 'an attack bonus against one target')
  bad(function(b) b.rules[3] = {id='m', kind='modify', figure='han', bonus={surges=1, against='door-a'}, text='A surge.'} end, 'a bonus in names the tactics do not read')
  bad(function(b) b.rules[3] = {id='l3', kind='locked', to='all', allow={['door-a']=7}, text='Seven.'} end, 'an allow value that means nothing')
end

do -- an ending an event reveals is hidden until then: the checker wants its revealing event, the tracker reports it
  local function hide(b) b.endings[2].hidden = true; table.insert(b.events[8].effects, {kind='revealEnding', ending='vader-down'}) end
  local function bad(change, label) local b = copy(base); change(b); yes(M.validate(b, T.UNITS), label) end
  local function good(change, label) local b = copy(base); change(b); eq(M.validate(b, T.UNITS), nil, label) end
  good(hide, 'Vader beaten, revealed when he arrives')
  bad(function(b) b.endings[2].hidden = true end, 'a hidden ending no event reveals')
  bad(function(b) b.events[8].effects[2] = {kind='revealEnding', ending='time'} end, 'revealing an ending that is not hidden')
  bad(function(b) hide(b); b.events[8].effects[2].ending = 'nonesuch' end, 'revealing an ending that does not exist')
  bad(function(b) hide(b); b.endings[2].hidden = 'yes' end, 'hidden is true or left out')
  good(function(b) hide(b); b.events[8].effects[2] = nil
    b.events[6].effects[1].options[3].effects[2] = {kind='revealEnding', ending='vader-down'} end, 'revealed in a choice option')

  local m = copy(base); hide(m)
  local early = M.new(m)
  eq(M.notify(early, {on='damaged', named='vader', amount=6, round=5}).ending, nil, 'not live before it is revealed')
  local ms = M.new(m)
  eq(ids(M.endings(ms)), 'rebels caches time held', 'the endings the table announces at the start')
  local out = M.notify(ms, {on='endOfRound', round=6})
  eq(ids(out.revealed), 'vader-down', 'the tracker reports the reveal'); eq(out.revealed[1].winner, 'rebel')
  yes(out.revealed[1].text, 'with its text for the table')
  eq(ids(M.endings(ms)), 'rebels vader-down caches time held', 'live from then on')
  eq(M.notify(ms, {on='damaged', named='vader', amount=4, round=7}).ending, nil)
  eq(M.notify(ms, {on='damaged', named='vader', amount=3, round=7}).ending.id, 'vader-down')
end

do -- a rule an event switches on starts switched off, so the table keeps it from the players until then
  local function bad(change, label) local b = copy(base); change(b); yes(M.validate(b, T.UNITS), label) end
  local function good(change, label) local b = copy(base); change(b); eq(M.validate(b, T.UNITS), nil, label) end
  bad(function(b) b.rules[2].active = nil end, 'an event enables a rule that is on from the start')
  good(function(b) b.rules[2].active = nil; table.insert(b.events[1].effects, {kind='disableRule', rule='artillery'}) end,
    'a rule switched off and on again may start on')
end

print('Imperial Assault mission format tests passed')

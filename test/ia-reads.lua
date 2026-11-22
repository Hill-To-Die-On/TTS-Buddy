-- Imperial Assault reads of the other side (phase S6 of docs/strategy.md, section 5): what the other side is going
-- for, read from the public board alone, checked against a table of hand-made positions; the position reads (low
-- health, isolated, already acted); the public facts the tendencies learn from; and tendencies moving a read by no
-- more than their bound. Pure Lua, offline.
local IDS = {'aftermath', 'target-of-opportunity'}
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile('tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel', 'match'}) do dofile('tts/imperial-assault/player/'..f..'.lua') end
for _,f in ipairs({'tts/strategy/core.lua', 'tts/strategy/explain.lua', 'tts/strategy/opponent.lua',
  'tts/imperial-assault/strategy/roles.lua', 'tts/imperial-assault/strategy/situation.lua',
  'tts/imperial-assault/strategy/rebel-plan.lua', 'tts/imperial-assault/strategy/reads.lua'}) do dofile(f) end
local T, E, V, M, O, R = IATactics, IAEval, IAView, IAMatch, StrategyOpponent, IAReads

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end
local function has(list, x) for _,v in ipairs(list or {}) do if v==x then return true end end return false end
local function clock() return os.clock and os.clock() or 0 end

local function match(id, heroes) return M.new{mission=IAMissions[id], heroes=heroes, seed=1} end
-- Put figures where a position says (everything named moved off first, so no two share a square).
local function place(m, at)
  for id in pairs(at) do m.s.figures[id].x, m.s.figures[id].y = -9, -9 end
  for id,xy in pairs(at) do m.s.figures[id].x, m.s.figures[id].y = xy[1], xy[2] end
end
-- A read of one position: the side reading, the figures where they were, then where they are now.
local function readOf(m, side, before, after)
  local model = R.model(side)
  if before then place(m, before); R.update(model, R.publicView(m)) end
  place(m, after)
  return R.update(model, R.publicView(m)), model
end

-- The table of positions ------------------------------------------------------------------------------------------------
-- Each row: the mission, who reads, the figures before and after, and the read expected (the objective first in
-- goingFor, or none), with what it must say.
local TOO_IMPERIAL = {['stormtrooper-1']={8,1}, ['stormtrooper-2']={7,5}, ['stormtrooper-3']={10,5}, ['officer-1']={14,7},
  ['probeDroid-1']={14,10}}
local function with(base, extra)
  local out = {}
  for k,v in pairs(base) do out[k] = v end
  for k,v in pairs(extra) do out[k] = v end
  return out
end
local ROWS = {
  {name='Target of Opportunity: Rebels moving on the Cell are going for the Saboteurs',
    mission='target-of-opportunity', heroes={'jyn', 'gaarkhan'}, side='imperial',
    before=with(TOO_IMPERIAL, {jyn={8,4}, gaarkhan={7,4}}), after=with(TOO_IMPERIAL, {jyn={2,8}, gaarkhan={3,8}}),
    top='open:cell-door',
    check=function(r, top)
      yes(has(top.frees, 'saboteur-1') and has(top.frees, 'saboteur-2'), 'the Cell door frees the Saboteurs')
      yes(has(top.enables, 'destroy:archive-door'), 'and they help with the Archive door')
      yes(has(top.by, 'jyn') and has(top.by, 'gaarkhan'), 'both heroes are on it')
    end},
  {name='Target of Opportunity: a hero walking to the terminal is going for the Tech test',
    mission='target-of-opportunity', heroes={'jyn', 'gaarkhan'}, side='imperial',
    before=with(TOO_IMPERIAL, {jyn={8,4}, gaarkhan={7,4}}), after=with(TOO_IMPERIAL, {jyn={12,8}, gaarkhan={11,7}}),
    top='interact:terminal',
    check=function(r, top) eq(r.runner, 'jyn', 'the hero nearest the terminal is the runner') end},
  {name='Target of Opportunity: heroes at the Archive door are going for the door, not yet the core behind it',
    mission='target-of-opportunity', heroes={'jyn', 'gaarkhan'}, side='imperial',
    before=with(TOO_IMPERIAL, {jyn={8,4}, gaarkhan={7,4}}), after=with(TOO_IMPERIAL, {jyn={8,8}, gaarkhan={9,8}}),
    top='destroy:archive-door'},
  {name='Target of Opportunity: heroes who have not moved and stand near nothing give no read',
    mission='target-of-opportunity', heroes={'jyn', 'gaarkhan'}, side='imperial',
    before=nil, after=with(TOO_IMPERIAL, {jyn={8,3}, gaarkhan={7,3}}),
    top=nil},
  {name='Aftermath: heroes through the Atrium door are going for the terminal there',
    mission='aftermath', heroes={'fenn', 'gaarkhan'}, side='imperial', open={'atrium-door'},
    before={fenn={3,1}, gaarkhan={2,2}}, after={fenn={9,6}, gaarkhan={10,6}},
    top='destroy:terminal-4'},
  {name='Target of Opportunity, read by the Rebels: Stormtroopers falling back on the terminal are guarding it',
    mission='target-of-opportunity', heroes={'jyn', 'gaarkhan'}, side='rebel',
    before=with(TOO_IMPERIAL, {jyn={8,3}, gaarkhan={7,3}}),
    after=with(TOO_IMPERIAL, {jyn={8,3}, gaarkhan={7,3}, ['stormtrooper-1']={12,8}, ['stormtrooper-2']={12,7}, ['stormtrooper-3']={13,9}}),
    top='protect:interact:terminal'},
  {name='Target of Opportunity, read by the Rebels: Stormtroopers closing on a lone hero are hunting her',
    mission='target-of-opportunity', heroes={'jyn', 'gaarkhan'}, side='rebel',
    before=with(TOO_IMPERIAL, {jyn={6,8}, gaarkhan={10,12}}),
    after=with(TOO_IMPERIAL, {jyn={6,8}, gaarkhan={10,12}, ['stormtrooper-1']={5,7}, ['stormtrooper-2']={7,7}, ['stormtrooper-3']={6,7}}),
    top='wound-all',
    check=function(r, top) eq(top.target, 'jyn', 'the hero they close on') end},
}

for _,row in ipairs(ROWS) do
  local m = match(row.mission, row.heroes)
  for _,d in ipairs(row.open or {}) do m.s.doors[d].open = true end
  local r = readOf(m, row.side, row.before, row.after)
  yes(r, row.name..': a read')
  eq(r.side, row.side, row.name..': the reading side')
  eq(r.about, row.side=='rebel' and 'imperial' or 'rebel', row.name..': about the other side')
  eq(r.top, row.top, row.name)
  local top = r.goingFor[1]
  if row.top then
    yes(top and top.objective==row.top, row.name..': first in goingFor')
    yes(top.weight>0 and top.weight<=1, row.name..': a weight from 0 to 1')
    local sum = 0
    for _,g in ipairs(r.goingFor) do sum = sum+g.weight end
    yes(math.abs(sum-1)<1e-9, row.name..': the weights share 1')
    if row.check then row.check(r, top) end
  else
    eq(#r.goingFor, 0, row.name..': nothing read')
  end
end

-- Position reads --------------------------------------------------------------------------------------------------------
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'})
  local g = m.s.figures.gaarkhan
  g.damage = T.stat(g, 'health')-2
  m.s.groups.jyn.used = m.s.groups.jyn.activations
  local r = readOf(m, 'imperial', nil, with(TOO_IMPERIAL, {jyn={13,9}, gaarkhan={2,8}}))
  local fg, fj = r.figures.gaarkhan, r.figures.jyn
  yes(fg and fj, 'a read of each hero')
  yes(fg.low and not fj.low, 'Gaarkhan, 2 health left, is low; Jyn is not')
  eq(fg.rest, R.DEFAULTS.rest, 'a low hero may rest: the base estimate')
  eq(fj.rest, nil, 'no rest estimate for a healthy hero')
  yes(fg.isolated and fj.isolated, 'both alone')
  yes(fj.acted and not fg.acted, 'Jyn has activated this round')
  eq(r.figures['stormtrooper-1'], nil, 'the reader\'s own figures are not read')
  -- a tendency for this side's seat moves the estimate, by no more than its bound
  local model = R.model('imperial')
  assert(O.tendencies(model, {schema=1, game='imperial-assault', side='imperial',
    tendencies={rests={lean=1, seen=12, bound=0.2}, objective={lean=-1, seen=12, bound=0.2}}}))
  local r2 = R.update(model, R.publicView(m))
  eq(r2.figures.gaarkhan.rest, O.move(R.DEFAULTS.rest, 1, 0.2), 'a group that rests: up by the bound')
  yes(math.abs(r2.figures.gaarkhan.rest-R.DEFAULTS.rest)<=0.2*R.DEFAULTS.rest+1e-12, 'never beyond it')
  yes(math.abs(r2.objectiveFirst-R.DEFAULTS.objectiveFirst)<=0.2*R.DEFAULTS.objectiveFirst+1e-12, 'nor for objectives first')
  yes(r2.objectiveFirst<R.DEFAULTS.objectiveFirst, 'a group that fights first: down')
  -- the Empire's own tendencies never reach a Rebel seat's model
  yes(not O.tendencies(R.model('rebel'), {schema=1, game='imperial-assault', side='imperial', tendencies={}}),
    'a Rebel model refuses the Imperial tendencies')
end

-- Only public views -----------------------------------------------------------------------------------------------------
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'})
  local model = R.model('imperial')
  local r, why = R.update(model, V.of(m, 'imperial'))
  eq(r, nil, 'an Imperial view, with the games master\'s secrets, is refused')
  yes(type(why)=='string' and why:find('public'), tostring(why))
  local pub = R.publicView(m)
  eq(pub.hidden, nil); eq(pub.secret, nil); eq(pub.team, nil); eq(pub.own, nil); eq(pub.legal, nil)
  yes(pub.state and pub.endings and pub.public, 'the board, the known endings, marked public')
  -- a Rebel seat's own view, with its team plan and secret, reads the same as the public view
  local rv = V.rebel(m.s, m.tracker, {revealed=m.revealed, done=m.done, doneBy=m.doneBy, own={'jyn'}, partners={'gaarkhan'},
    secret={plan='round the back'}, team={id='a plan', intents={}}, legal={}})
  local a = R.update(R.model('rebel'), rv)
  local b = R.update(R.model('rebel'), pub)
  yes(a and b, 'both read')
  eq(#a.goingFor, #b.goingFor); eq(a.top, b.top)
end

-- Facts for the tendencies: public facts only ------------------------------------------------------------------------
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'})
  place(m, with(TOO_IMPERIAL, {jyn={12,8}, gaarkhan={2,8}}))
  local model = R.model('imperial')
  R.update(model, R.publicView(m))
  -- Jyn passes the terminal test: progress on a Rebel objective
  m.done.terminal = true; m.doneBy['jyn|terminal'] = true
  R.update(model, R.publicView(m))
  -- a Stormtrooper is hit, nothing else moves on: a fight
  m.s.figures['stormtrooper-1'].damage = 1
  R.update(model, R.publicView(m))
  -- the round ends: Gaarkhan, low, rested (strain down); both heroes stood apart
  local g = m.s.figures.gaarkhan
  g.damage, g.strain = T.stat(g, 'health')-2, 3
  R.update(model, R.publicView(m))
  g.strain = 0
  m.s.round = 2
  R.update(model, R.publicView(m))
  local kinds = {}
  for _,f in ipairs(O.facts(model)) do
    kinds[f.kind] = (kinds[f.kind] or 0)+1
    eq(f.side, 'rebel', 'facts about the Rebels only')
    for k,v in pairs(f) do
      yes(k=='kind' or k=='side' or k=='round' or k=='figure', 'only public fields: '..tostring(k))
      yes(type(v)~='table', 'plain values')
    end
  end
  eq(kinds.progress, 1, 'the terminal test')
  eq(kinds.fight, 1, 'the hit on a Stormtrooper')
  eq(kinds.rest, 1, 'Gaarkhan rested while low')
  eq(kinds.apart, 2, 'two heroes apart at the round\'s end')
end

-- The hook for the planners (S5, S7): one model kept on a side's planner, fed the public view ------------------------
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'})
  local planner = IARebelPlan.planner('imperial')
  place(m, with(TOO_IMPERIAL, {jyn={8,4}, gaarkhan={7,4}}))
  yes(R.forPlanner(planner, R.publicView(m)), 'a read')
  local model = planner.opponent
  eq(model.side, 'imperial', 'a model for the planner\'s side')
  place(m, with(TOO_IMPERIAL, {jyn={2,8}, gaarkhan={3,8}}))
  local r = R.forPlanner(planner, R.publicView(m))
  eq(planner.opponent, model, 'the same model kept')
  eq(r.top, 'open:cell-door')
  eq(O.bias(model, 'open:cell-door'), 1+O.DEFAULTS.bound, 'the Empire\'s guard on the Cell weighted up by the bound')
  eq(O.bias(model, 'interact:terminal'), 1, 'and nothing else')
  eq((R.forPlanner(planner, IASituation.imperialView(m))), nil, 'the planner\'s own view is not public')
end

-- The cost of a read: once a decision, against the planner's budget --------------------------------------------------
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'})
  local model = R.model('imperial')
  local t0 = clock()
  R.update(model, R.publicView(m))
  local first = clock()-t0
  t0 = clock()
  for i=1,5 do m.s.figures.jyn.x = 8+(i%2); R.update(model, R.publicView(m)) end
  local again = (clock()-t0)/5
  print(string.format('IA reads: first read %.0f ms, a read after a move %.0f ms (Fengari)', first*1000, again*1000))
  yes(again<1.0, 'a read after a move costs well under the 2 s planning budget')
end

print('Imperial Assault reads tests passed')

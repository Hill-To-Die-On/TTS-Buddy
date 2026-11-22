-- Imperial Assault: the Imperial team plan (phase S5 of docs/strategy.md, sections 1.3, 3, 4 and 10). The Empire's
-- planner (IAImperialPlan, the same machine as the Rebels' on the Imperial view) adds the clock as a piece of its own,
-- the Rebels' runner as the priority target and the Empire's own templates; IAImperial adds the plan's terms for its
-- own groups. Run from test/ia-rebel-plan.lua (src/run-lua.js runs that suite), or alone. Pure Lua, offline.
local IDS = {'aftermath', 'a-simple-task', 'breaking-point', 'target-of-opportunity', 'under-siege'}
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile('tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel', 'match'}) do dofile('tts/imperial-assault/player/'..f..'.lua') end
dofile('tts/strategy/core.lua')
dofile('tts/strategy/explain.lua')
dofile('tts/imperial-assault/strategy/roles.lua')
dofile('tts/imperial-assault/strategy/situation.lua')
dofile('tts/imperial-assault/strategy/rebel-plan.lua')
dofile('tts/imperial-assault/strategy/imperial-plan.lua')
local T, M, C, S, RP, IP, I = IATactics, IAMatch, StrategyCore, IASituation, IARebelPlan, IAImperialPlan, IAImperial

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end
local function has(list, x) for _,v in ipairs(list or {}) do if v==x then return true end end return false end
local function clock() return os.clock and os.clock() or 0 end

local function match(id, heroes, extra)
  local o = {mission=IAMissions[id], heroes=heroes, seed=1}
  for k,v in pairs(extra or {}) do o[k] = v end
  return M.new(o)
end
local function planOf(m)
  local p = m.plans.imperial
  RP.update(p, M.planView(m, 'imperial'))
  return p
end
-- every plan the planner could make now, by template id
local function plans(m)
  local p = m.plans.imperial
  local sit = C.situation(p.adapter, M.planView(m, 'imperial'))
  local out = {}
  for _,plan in ipairs(C.plans(p.adapter, sit, p.set.core)) do out[plan.id] = plan end
  return out, sit
end

do -- named settings, merged and checked
  local set = assert(IP.settings())
  yes(set.core and set.situation and set.imperial, 'three parts')
  eq(set.core.partial, 0, 'no partial credit for a hold that runs out after the round limit')
  eq(IP.settings({imperial={runnerFactor=2}}).imperial.runnerFactor, 2)
  eq(IP.settings({imperial={nope=1}}), nil, 'an unknown setting is refused')
  eq(IP.settings({nope=1}), nil, 'an unknown part is refused')
  yes(type(S.DEFAULTS.steerHold)=='number' and type(S.DEFAULTS.steerFocus)=='number', 'the new steer weights are named')
end

do -- off by default: no Imperial planner, no plan in the Imperial view, so the floor plays as before
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'})
  eq(m.plans.imperial, nil, 'no Imperial planner unless asked')
  eq(IAView.of(m, 'imperial').hidden.plan, nil, 'and no plan in the view')
  local m2 = match('target-of-opportunity', {'jyn', 'gaarkhan'}, {imperialPlan=true})
  yes(m2.plans.imperial and m2.plans.imperial.adapter, 'imperialPlan=true gives the Empire its planner')
  eq(m2.plans.imperial.team, IP.team, 'the S5 planner, not S4\'s bare one')
end

-- Hold the clock: the clock alone works the hold, at a rate that runs it out by the round limit -----------------------
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'}, {imperialPlan=true})
  local all, sit = plans(m)
  local hold = sit.objective.hold
  yes(hold and hold.limit==6, 'a hold to round 6')
  local clockPiece = sit.piece.clock
  yes(clockPiece and clockPiece.clock, 'the clock is a piece of the Imperial situation')
  local r = sit.adapter.rate(clockPiece, hold, sit, nil)
  yes(math.abs(r-1/6)<1e-9, 'the clock runs the hold out in six rounds, got '..tostring(r))
  for _,p in ipairs(sit.pieces) do
    if not p.clock then eq((sit.adapter.rate(p, hold, sit, nil)), 0, p.id..' does not make the hold surer by standing about') end
  end
  -- with nothing but the clock, the hold runs out exactly at the round limit
  local bare = all['hold:held']
  yes(bare and math.abs(bare.expect.finish-6)<1e-6, 'the bare hold runs out at round 6, got '..tostring(bare and bare.expect.finish))
  -- the race: two heroes at baseline can't reach the data core, so the Rebels' best plan doesn't finish and the hold
  -- is nearly sure even with nothing done
  local ctx = m.plans.imperial.adapter.read(sit.view)
  eq(ctx.rebelFinish, math.huge, 'the Rebels cannot finish in Target of Opportunity')
  yes(bare.expect.chance>0.9, 'so the bare hold is nearly sure, got '..tostring(bare.expect.chance))
  -- the plan's copy leaves the clock out: it is not a group the floor moves
  local p = planOf(m)
  for _,i in ipairs(IP.team(p).intents) do yes(i.piece~='clock', 'no intent for the clock') end
end
do -- Aftermath: the Rebels would destroy the terminals well before round 6, so the bare hold is a poor bet and guards
  -- on the terminals (which slow them) make it surer
  local m = match('aftermath', {'fenn', 'gaarkhan'}, {imperialPlan=true})
  local all, sit = plans(m)
  local ctx = m.plans.imperial.adapter.read(sit.view)
  yes(ctx.rebelFinish<5, 'the Rebels\' plan finishes before round 6, got '..tostring(ctx.rebelFinish))
  eq(sit.objective.hold.deadline, 1+ctx.rebelFinish-1, 'the hold\'s deadline is when they would finish')
  local bare, screened = all['hold:outlasted'], all['screen:outlasted']
  yes(bare.expect.chance<0.2, 'the bare hold is a poor bet, got '..tostring(bare.expect.chance))
  yes(screened.expect.chance>bare.expect.chance+0.2, 'guards make it surer')
end

-- The runner: the Rebels' priority figure, read from the Rebels' situation as the Empire sees it -----------------------
do
  -- Target of Opportunity at the start: Jyn, the best tech dice, has the fewest rounds to the terminal test
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan'}, {imperialPlan=true})
  local p = planOf(m)
  local fid, why = IP.runner(p.adapter.read(M.planView(m, 'imperial')))
  eq(fid, 'jyn', 'the runner in Target of Opportunity'); eq(why, 'next step')
  eq(IP.team(p).focus, 'jyn', 'the plan\'s focus is the runner')
  -- A Simple Task with the formula carried: the carrier, whatever else is nearer
  local m2 = match('a-simple-task', {'jyn', 'gaarkhan'}, {imperialPlan=true})
  m2.s.figures.gaarkhan.carrying = {formula=true}
  m2.s.tokens.formula.active = false
  local p2 = planOf(m2)
  local fid2, why2 = IP.runner(p2.adapter.read(M.planView(m2, 'imperial')))
  eq(fid2, 'gaarkhan', 'the carrier is the runner'); eq(why2, 'carrying')
  local h = p2.obj['hunt:runner']
  yes(h and h.kind=='hunt' and has(h.figures, 'gaarkhan'), 'a hunt on the runner')
  -- a guard on the Rebels' way out stands on the exit itself
  local block = false
  for _,i in ipairs(IP.team(p2).intents) do if i.block then block = true end end
  yes(block, 'a group blocks the way out')
  -- no runner when the Rebels only hold out (Under Siege, Breaking Point)
  local m3 = match('breaking-point', {'fenn', 'gaarkhan', 'diala'}, {imperialPlan=true})
  local p3 = planOf(m3)
  eq((IP.runner(p3.adapter.read(M.planView(m3, 'imperial')))), nil, 'no runner in Breaking Point')
  eq(IP.team(p3).focus, nil)
end

-- The position test (S5's acceptance 3): the Empire's priority target is the runner --------------------------------------
-- (A Simple Task. Jyn and Gaarkhan side by side near the entrance, Gaarkhan carrying the formula; a Stormtrooper that
-- can shoot either. The floor alone shoots Jyn, whose white die makes her the softer target; with the plan it shoots
-- the carrier.)
do
  local function target(withPlan)
    local m = match('a-simple-task', {'jyn', 'gaarkhan'}, {imperialPlan=true})
    local s = m.s
    s.figures.jyn.x, s.figures.jyn.y = 6, 13
    s.figures.gaarkhan.x, s.figures.gaarkhan.y = 7, 13
    s.figures['stormtrooper-1'].x, s.figures['stormtrooper-1'].y = 10, 12
    s.figures.gaarkhan.carrying = {formula=true}
    s.tokens.formula.active = false
    eq(T.check(s), nil, 'a legal test position')
    s.turn = 'imperial'
    yes(T.act(s, {type='activate', group='stormtrooper', figure='stormtrooper-1'}), 'the Stormtrooper activates')
    local attacks = {}
    for _,c in ipairs(M.legal(m)) do if c.type=='attack' then attacks[#attacks+1] = c end end
    local both = {}
    for _,c in ipairs(attacks) do both[c.target] = true end
    yes(both.jyn and both.gaarkhan, 'it can shoot either hero')
    planOf(m)
    local v = IAView.of(m, 'imperial')
    v.legal = attacks
    if not withPlan then v.hidden.plan = nil end
    return I.choose(s, m.tracker, v, m.settings).target
  end
  eq(target(false), 'jyn', 'the floor alone shoots Jyn')
  eq(target(true), 'gaarkhan', 'the plan Empire shoots the runner')
end

-- Under Siege: the capture sites are the Empire's jobs, behind the doors it has to break ---------------------------------
do
  local m = match('under-siege', {'fenn', 'gaarkhan', 'diala'}, {imperialPlan=true})
  local all, sit = plans(m)
  local sites = 0
  for _,o in ipairs(sit.objectives) do if o.kind=='stand' and o.control then sites = sites+1 end end
  eq(sites, 5, 'five capture sites to stand on')
  local secured = sit.objective['all:secured']
  yes(secured and not secured.impossible and secured.count==4, 'four of them secured is the Empire\'s ending')
  local rush = all['rush:overrun']
  yes(rush and rush.goal=='all:secured', 'a plan for the sites, got '..tostring(rush and rush.goal))
  -- a site secured is claimed: by the rules it counts once, so the plan moves on to the others
  m.facts[#m.facts+1] = {on='secured', side='imperial', target='site-junction', kind='capture', round=1}
  local _, sit2 = plans(m)
  eq(sit2.objective['stand:site-junction'].progress, 1, 'the secured site is done')
  yes(math.abs(sit2.objective['all:secured'].progress-0.25)<1e-9, 'one of four')
  for _,id in ipairs(sit2.objective['all:secured'].needs) do yes(id~='stand:site-junction', 'not planned again') end
  -- the steer: ending on the site's very square is worth more than standing next to it
  local i = {piece='stormtrooper', task='work', target='stand:site-junction', weight=1, kind='stand', object='site-junction'}
  yes(S.steer(i, {type='place', spaces=0, hold=true})>S.steer(i, {type='place', spaces=1, hold=true})+S.DEFAULTS.steerMove,
    'on the site beats beside it by more than a space')
  eq(S.steer(i, {type='place', spaces=0}), 0, 'without the floor asking, no hold term (the Rebels\' floor is as S4 left it)')
end

-- Breaking Point: the Empire's own ending, the caches, is planned and steered -------------------------------------------
do
  local m = match('breaking-point', {'fenn', 'gaarkhan', 'diala'}, {imperialPlan=true})
  local all = plans(m)
  yes(all['rush:supplies-gone'], 'a plan for the caches')
  local working = 0
  for _,t in ipairs(all['rush:supplies-gone'].tasks) do
    if t.piece~='clock' and t.task=='work' and tostring(t.target):find('^destroy:') then working = working+1 end
  end
  yes(working>0, 'a group works on a cache or a door in the way')
end

-- The terms: focus, chase and the hold need the plan's own fields, so no Rebel term changes ---------------------------
do
  eq(S.focus({focus='gaarkhan'}, {type='attack', target='gaarkhan', ev=2}), 2*S.DEFAULTS.steerFocus)
  eq(S.focus({focus='gaarkhan'}, {type='attack', target='jyn', ev=2}), 0)
  eq(S.focus({}, {type='attack', target='gaarkhan', ev=2}), 0, 'no focus without a plan')
  local h = {piece='trandoshanElite', task='work', target='hunt:runner', weight=1, kind='hunt', figures={'gaarkhan'}}
  yes(S.steer(h, {type='place', spaces=1, chase=true})>S.steer(h, {type='place', spaces=4, chase=true}), 'a hunt closes in')
  local w = {piece='jyn', task='work', target='hunt:officer', weight=1, kind='hunt', figures={'officer-1'}}
  eq(S.steer(w, {type='place', spaces=4}), -4*S.DEFAULTS.steerMove, 'a Rebel work intent on a hunt moves as in S4')
end

-- Planning time per decision: Target of Opportunity and Under Siege (the largest Core map), against the 2 s budget ------
do
  local function worst(id, heroes)
    local m = match(id, heroes, {imperialPlan=true})
    local p = m.plans.imperial
    local w = 0
    for k=1,3 do
      m.s.round = k
      local t0 = clock()
      RP.update(p, M.planView(m, 'imperial'))
      w = math.max(w, clock()-t0)
    end
    return w
  end
  local too, siege = worst('target-of-opportunity', {'jyn', 'gaarkhan'}), worst('under-siege', {'fenn', 'gaarkhan', 'diala'})
  print(string.format('Imperial plan per decision, worst of three: Target of Opportunity %.2f s, Under Siege %.2f s', too, siege))
  yes(too<2 and siege<2, 'within the 2 s budget')
end

print('Imperial Assault Imperial team plan tests passed')

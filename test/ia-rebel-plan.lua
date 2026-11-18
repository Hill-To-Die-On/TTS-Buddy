-- Imperial Assault: the Rebel team plan (phase S4 of docs/strategy.md, sections 1.1 to 1.3, 3 and 10). One planner for
-- the Rebel side, fed only the Rebel view, makes a team plan with the shared core (StrategyCore) over the IA situation
-- (IASituation); each Rebel Buddy seat gets a copy (rv.team) and the floor (IARebel) adds the plan's intent terms to
-- the scores it already computes. Also the two situation gaps S4 settles: secret face-down tokens (The Spice Job's
-- keycard) and a step that named itself as its own need (A Simple Task's hangar terminal). Pure Lua, offline.
local IDS = {'aftermath', 'a-simple-task', 'target-of-opportunity', 'the-spice-job', 'under-siege'}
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
local T, E, V, M, C, S, P, R = IATactics, IAEval, IAView, IAMatch, StrategyCore, IASituation, IARebelPlan, IARebel

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end
local function has(list, x) for _,v in ipairs(list or {}) do if v==x then return true end end return false end
local function clock() return os.clock and os.clock() or 0 end
local function cheb(a, x, y) return math.max(math.abs(a[1]-x), math.abs(a[2]-y)) end

-- A plain rendering, keys sorted, for comparing two runs (the map and unit cards left out).
local function render(v, seen)
  seen = seen or {}
  if type(v)=='number' then return string.format('%.6g', v) end
  if type(v)~='table' then return tostring(v) end
  if seen[v] then return '<loop>' end
  seen[v] = true
  local ks = {}
  for k in pairs(v) do if k~='map' and k~='unit' and k~='view' and k~='adapter' then ks[#ks+1] = k end end
  table.sort(ks, function(a, b) return tostring(a)<tostring(b) end)
  local out = {}
  for _,k in ipairs(ks) do out[#out+1] = tostring(k)..'='..render(v[k], seen) end
  seen[v] = nil
  return '{'..table.concat(out, ',')..'}'
end
local function tablesOf(v, seen)
  seen = seen or {}
  if type(v)~='table' or seen[v] then return seen end
  seen[v] = true
  for k,x in pairs(v) do tablesOf(k, seen); tablesOf(x, seen) end
  return seen
end

local function buddies(id, heroes, seed, extra)
  local rebels = {}
  for i,h in ipairs(heroes) do rebels[i] = {id='seat-'..i, kind='buddy', heroes={h}} end
  local o = {mission=IAMissions[id], heroes=heroes, seed=seed or 1, rebels=rebels}
  for k,v in pairs(extra or {}) do o[k] = v end
  return M.new(o)
end

do -- named settings, merged and checked
  local set = assert(P.settings())
  yes(set.core and set.core.risk and set.core.stepTempo, 'the core weights for IA Rebel plans')
  eq(P.settings({core={risk=0.5}}).core.risk, 0.5)
  eq(P.settings({core={nope=1}}), nil, 'an unknown core weight is refused')
  eq(P.settings({nope=1}), nil, 'an unknown part is refused')
  yes(type(S.DEFAULTS.steerMove)=='number' and type(S.DEFAULTS.steerWork)=='number', 'the steer weights are named')
end

-- The steer term: plans steer, the floor chooses ------------------------------------------------------------------------
do
  local i = {piece='jyn', task='work', target='interact:terminal', weight=1, kind='interact', object='terminal'}
  yes(S.steer(i, {type='place', spaces=1})>S.steer(i, {type='place', spaces=5}), 'nearer the intent\'s place scores more')
  yes(S.steer(i, {type='interact', target='terminal'})>0, 'working the intent\'s objective scores')
  eq(S.steer(i, {type='interact', target='crate-1'}), 0, 'another interaction does not')
  eq(S.steer({piece='jyn', task='reserve', weight=0}, {type='place', spaces=3}), 0, 'a piece in reserve is not steered')
  local door = {piece='saboteur', task='work', target='destroy:archive-door', weight=1, kind='destroy', object='archive-door'}
  yes(S.steer(door, {type='attack', target='archive-door', ev=1})>S.steer(door, {type='attack', target='archive-door', ev=0.2}),
    'an attack on the intent\'s target counts by the damage it can expect')
  eq(S.steer(door, {type='attack', target='stormtrooper-1', ev=3}), 0, 'an attack elsewhere is the floor\'s business')
  local sc = {piece='gaarkhan', task='screen', target='jyn', weight=0.5}
  yes(S.steer(sc, {type='place', spaces=1})>S.steer(sc, {type='place', spaces=6}), 'a screen keeps near the piece it screens')
  yes(S.steer(sc, {type='attack', target='officer', threatens=true, ev=2})>0, 'and hits what threatens it')
  -- the adapter's steer is that term (no longer a stub)
  local a = S.adapter('rebel')
  eq(a.steer(i, {type='interact', target='terminal'}, 5), S.steer(i, {type='interact', target='terminal'}))
  -- and StrategyCore.steer adds it to the floor's score for the piece it is for
  eq(C.steer(a, {i}, 'jyn', {type='interact', target='terminal'}, 5), 5+S.steer(i, {type='interact', target='terminal'}))
  eq(C.steer(a, {i}, 'gaarkhan', {type='interact', target='terminal'}, 5), 5)
end

-- Secret face-down tokens: a rule naming tokens the view doesn't show stands for every hidden one ------------------------
local function spice(swap)
  local m = buddies('the-spice-job', {'fenn', 'gaarkhan'}, 5)
  local holderOf = {}
  for _,id in ipairs(m.s.order) do for tid in pairs(m.s.figures[id].carrying or {}) do holderOf[tid] = id end end
  yes(holderOf.keycard and holderOf['decoy-1'], 'the keycard and a decoy are dealt under figures')
  if swap then
    local a, b = m.s.figures[holderOf.keycard], m.s.figures[holderOf['decoy-1']]
    a.carrying.keycard, b.carrying['decoy-1'] = nil, nil
    a.carrying['decoy-1'], b.carrying.keycard = true, true
  end
  return m, holderOf
end
local function sitText(sit)
  local out = {}
  for _,o in ipairs(sit.objectives) do
    out[#out+1] = render({id=o.id, kind=o.kind, needs=o.needs, holders=o.holders, odds=o.odds, place=o.place, progress=o.progress,
      value=o.value, impossible=o.impossible})
  end
  return table.concat(out, '\n')
end
do
  local m1, holderOf = spice(false)
  local m2 = spice(true)
  local v1, v2 = M.planView(m1, 'rebel'), M.planView(m2, 'rebel')
  local a1, a2 = S.adapter('rebel'), S.adapter('rebel')
  local s1, s2 = C.situation(a1, v1), C.situation(a2, v2)
  -- the doors open for whoever carries the keycard: a node to take it from whichever figure holds a secret token,
  -- each holder as likely as the next
  local door = s1.objective['open:spice-north'] or s1.objective['open:spice-east']
  yes(door, 'a node for the keycard door')
  local take = nil
  for _,n in ipairs(door.needs) do if s1.objective[n] and s1.objective[n].kind=='take' then take = s1.objective[n] end end
  yes(take, 'the keycard door needs a token taken from its holder first')
  eq(#(take.holders or {}), 3, 'three figures may hold it')
  for _,fid in pairs(holderOf) do yes(has(take.holders, fid), fid..' is one of the holders') end
  yes(math.abs((take.odds or 0)-1/3)<1e-9, 'each holder one chance in three, got '..tostring(take.odds))
  for _,str in ipairs({sitText(s1)}) do yes(not str:find('keycard', 1, true) and not str:find('decoy', 1, true), 'no token id in the situation') end
  -- paired: the keycard and a decoy swapped give the same situation and the same plan
  eq(sitText(s2), sitText(s1), 'the same situation whichever figure holds the keycard')
  local set = P.settings().core
  local d1, d2 = C.decide(a1, v1, nil, nil, set), C.decide(a2, v2, nil, nil, set)
  eq(render(d2.plan), render(d1.plan), 'and the same plan')
  -- a dropped secret token is on the board: taking it is worked from its square
  local holder = m1.s.figures[holderOf['decoy-2'] or holderOf['decoy-1']]
  local tid = next(holder.carrying)
  holder.carrying[tid] = nil
  m1.s.tokens[tid].x, m1.s.tokens[tid].y, m1.s.tokens[tid].active = holder.x, holder.y, true
  holder.alive = false
  local s3 = C.situation(S.adapter('rebel'), M.planView(m1, 'rebel'))
  local take3 = nil
  for _,o in ipairs(s3.objectives) do if o.kind=='take' then take3 = o end end
  yes(take3, 'still a node to take the keycard')
  local onSquare = false
  for _,sq in ipairs(take3.place or {}) do if sq[1]==holder.x and sq[2]==holder.y then onSquare = true end end
  yes(onSquare, 'the dropped token\'s square is one place to take it')
end

-- A Simple Task: no step needs itself, so the plan can finish ------------------------------------------------------------
do
  local m = buddies('a-simple-task', {'fenn', 'gaarkhan'}, 1)
  local a = S.adapter('rebel')
  local view = M.planView(m, 'rebel')
  local sit = C.situation(a, view)
  for _,o in ipairs(sit.objectives) do for _,n in ipairs(o.needs) do yes(n~=o.id, o.id..' needs itself') end end
  local d = C.decide(a, view, nil, nil, P.settings().core)
  yes(d.plan and d.plan.expect.finish<math.huge, 'the formula plan finishes within the horizon')
  local working = 0
  for _,t in ipairs(d.plan.tasks) do if t.task=='work' or t.task=='enable' then working = working+1 end end
  yes(working>0, 'somebody works on it')
  -- nobody is steered to wait at the exit without the formula
  local p = P.new()
  P.update(p, view)
  for _,i in ipairs(P.team(p).intents) do eq(i.kind=='escape' and i.place and #i.place or nil, nil, 'a place at the exit for '..i.piece) end
  -- once a hero carries the formula, only that hero can take it out
  local f = m.s.figures.gaarkhan
  f.carrying = {formula=true}
  m.s.tokens.formula.active = false
  local sit2 = C.situation(S.adapter('rebel'), M.planView(m, 'rebel'))
  local out = sit2.objective['escape:rebel']
  yes(out, 'the way out')
  yes(sit2.adapter.rate(sit2.piece.gaarkhan, out, sit2, nil)>0, 'the carrier can leave')
  eq(sit2.adapter.rate(sit2.piece.fenn, out, sit2, nil), 0, 'the other hero cannot leave with it')
end

-- The planner: one per side, fed only its side's view; re-plans each round and on a trigger ------------------------------
do
  local m = buddies('target-of-opportunity', {'jyn', 'gaarkhan'}, 1, {plan=true})
  yes(m.plans and m.plans.rebel, 'the match holds a Rebel planner')
  eq(m.plans.imperial, nil, 'and no Imperial one unless asked')
  local p = m.plans.rebel
  local plan = P.update(p, M.planView(m, 'rebel'))
  yes(plan, 'a plan')
  eq(plan.goal, 'destroy:data-core')
  eq(plan.steps[1], 'interact:terminal', 'the terminal first')
  eq(plan.assign.jyn.target, 'interact:terminal', 'Jyn, with the best tech dice, takes the terminal')
  eq(plan.assign.gaarkhan.target, 'open:cell-door', 'Gaarkhan goes ahead to open the Cell door once it is unlocked')
  local n = #p.times
  P.update(p, M.planView(m, 'rebel'))
  eq(#p.times, n, 'nothing changed: no new plan')
  -- a trigger: the terminal test passes and the Cell door is unlocked
  m.done.terminal = true
  IARunner.unlockDoor(m, 'cell-door')
  local plan2 = P.update(p, M.planView(m, 'rebel'))
  eq(#p.times, n+1, 'progress re-plans')
  eq(plan2.steps[1], 'open:cell-door', 'now the Cell door')
  -- a new round re-plans too
  m.s.round = 2
  P.update(p, M.planView(m, 'rebel'))
  eq(#p.times, n+2, 'a new round re-plans')
  -- the team copy: plain data, no table of the planner's, with a place for each working intent
  local team = P.team(p)
  local mine = tablesOf(p)
  for t in pairs(tablesOf(team)) do yes(not mine[t], 'the team copy shares no table with the planner') end
  local seen = false
  for _,i in ipairs(team.intents) do
    if i.piece=='gaarkhan' then seen = true; eq(i.object, 'cell-door'); yes(#i.place>0, 'the Cell door\'s squares') end
  end
  yes(seen, 'an intent for Gaarkhan')
  -- each Rebel Buddy seat gets its own copy as rv.team
  local rv1 = M.rebelView(m, m.rebels[1], M.legal(m))
  local rv2 = M.rebelView(m, m.rebels[2], M.legal(m))
  yes(rv1.team and rv2.team and rv1.team~=rv2.team, 'a copy each')
  for t in pairs(tablesOf(rv1.team)) do yes(not mine[t], 'rv.team shares no table with the planner') end
  eq(render(rv1.team), render(team), 'the same plan')
end

-- The floor follows the plan: Gaarkhan heads for the Cell door instead of where the floor alone would go ---------------
-- (Jyn beside the terminal, Gaarkhan at the crossing, the Imperial figures well away: the floor alone takes him to the
-- terminal too, the nearest objective; the plan sends him ahead to the Cell door, to open it once Jyn unlocks it.)
do
  local PLACE = {jyn={12,8}, gaarkhan={8,8}, ['stormtrooper-1']={8,1}, ['stormtrooper-2']={7,4}, ['stormtrooper-3']={10,4},
    ['officer-1']={13,5}, ['probeDroid-1']={13,6}}
  local function firstMove(plan)
    local m = buddies('target-of-opportunity', {'jyn', 'gaarkhan'}, 1, {plan=plan})
    for id in pairs(PLACE) do m.s.figures[id].x, m.s.figures[id].y = -9, -9 end
    for id,at in pairs(PLACE) do m.s.figures[id].x, m.s.figures[id].y = at[1], at[2] end
    eq(T.check(m.s), nil, 'a legal test position')
    m.s.turn = 'rebel'
    if plan then
      P.update(m.plans.rebel, M.planView(m, 'rebel'))
      eq(m.plans.rebel.plan.assign.gaarkhan.target, 'open:cell-door', 'the plan sends Gaarkhan to the Cell door')
    end
    T.act(m.s, {type='activate', group='gaarkhan', figure='gaarkhan'})
    local c = nil
    for _=1,4 do
      c = R.choose(M.rebelView(m, m.rebels[2], M.legal(m)))
      if c.to then break end
      T.act(m.s, c)
    end
    return c, m
  end
  local cell = {3, 10}
  local floor = firstMove(false)
  local planned, m = firstMove(true)
  yes(planned and planned.to, 'it moves, got '..tostring(planned and planned.key))
  local fx, fy = T.parsePos(floor.to or '0,0')
  local px, py = T.parsePos(planned.to)
  yes(cheb(cell, px, py)<cheb(cell, fx, fy), 'nearer the Cell door than the floor alone goes: '..planned.to..' against '..tostring(floor.to))
  -- the scripted stand-in for a person doesn't read the plan, and a seat steers only its own pieces
  local view = M.rebelView(m, m.rebels[2], M.legal(m))
  local bare = M.rebelView(m, m.rebels[2], M.legal(m))
  bare.team = nil
  eq(render(IARebelBot.choose(view)), render(IARebelBot.choose(bare)), 'a person plays as if there were no plan')
  local other = M.rebelView(m, m.rebels[1], M.legal(m))
  local otherBare = M.rebelView(m, m.rebels[1], M.legal(m))
  otherBare.team = nil
  eq(render((R.choose(other))), render((R.choose(otherBare))), 'Jyn\'s seat proposes for Gaarkhan as if there were no plan')
end

-- Planning time per decision: Target of Opportunity and Under Siege (the largest Core map), against the 2 s budget ------
do
  local function worst(id, heroes)
    local m = buddies(id, heroes, 1, {plan=true})
    local p = m.plans.rebel
    local w = 0
    for k=1,3 do
      m.s.round = k
      local t0 = clock()
      P.update(p, M.planView(m, 'rebel'))
      w = math.max(w, clock()-t0)
    end
    return w
  end
  local too, siege = worst('target-of-opportunity', {'jyn', 'gaarkhan'}), worst('under-siege', {'jyn', 'gaarkhan'})
  print(string.format('Rebel plan per decision, worst of three: Target of Opportunity %.2f s, Under Siege %.2f s', too, siege))
  yes(too<2 and siege<2, 'within the 2 s budget')
end

-- The Imperial team plan (strategy S5) has its own file, run from here so src/run-lua.js runs it with this suite.
dofile('test/ia-imperial-plan.lua')

print('Imperial Assault Rebel team plan tests passed')

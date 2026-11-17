-- Imperial Assault situation and objective graphs (phase S3 of docs/strategy.md, sections 1.2, 4 and 10): the IA
-- adapter for the shared strategy core, read from each side's own view. Target of Opportunity's enabler chain with
-- rates from IAEval, a graph for both sides in every Core mission with a reachable chain for every Rebel ending the
-- Rebels know of, separation from the Empire's secrets, the plan the core makes with it, and the time it takes.
-- Pure Lua, offline.
local IDS = {'aftermath', 'a-new-threat', 'a-simple-task', 'breaking-point', 'brushfire', 'captured', 'chain-of-command',
  'desperate-hour', 'drawn-in', 'fly-solo', 'friends-of-old', 'generous-donations', 'high-moon', 'homecoming',
  'imperial-hospitality', 'impounded', 'incoming', 'indebted', 'last-stand', 'loose-cannon', 'luxury-cruise',
  'means-of-production', 'sorry-about-the-mess', 'target-of-opportunity', 'temptation', 'the-source', 'the-spice-job',
  'under-siege', 'vipers-den', 'wanted'}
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
local T, E, V, M, C, S = IATactics, IAEval, IAView, IAMatch, StrategyCore, IASituation

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end
local function clock() return os.clock and os.clock() or 0 end
local function has(list, x) for _,v in ipairs(list or {}) do if v==x then return true end end return false end

-- The Rebels' public briefing, as the live table gives it (agent/play.lua, publicTracker): only the endings the
-- players know of and the rules switched on. IAMatch passes its whole tracker, which still holds hidden endings and
-- inactive rules (recorded in project_memory/operations/contradictions.md), so the tests build the view as the table does.
local function publicTracker(m)
  local ms = m.tracker
  local pub = {id=ms.mission.id, name=ms.mission.name, rules={}, endings=IAMission.endings(ms)}
  for _,r in ipairs(ms.mission.rules or {}) do if ms.rules[r.id] then pub.rules[#pub.rules+1] = r end end
  return {mission=pub, rules=ms.rules, revealed=ms.revealed}
end
local function party(mission)
  local out = {}
  for _,h in ipairs(mission.setup.requiredHeroes or {}) do out[#out+1] = h end
  for _,h in ipairs({'jyn', 'gaarkhan', 'fenn', 'mak', 'diala', 'gideon'}) do
    if not has(out, h) and #out<3 then out[#out+1] = h end
  end
  return out
end
local function match(id, heroes, seed, activations)
  local mission = IAMissions[id]
  return M.new{mission=mission, heroes=heroes or party(mission), seed=seed or 1, activations=activations}
end
local function rebelView(m) return V.rebel(m.s, publicTracker(m), {revealed=m.revealed, done=m.done, doneBy=m.doneBy}) end
local function situation(side, view) local a = S.adapter(side) return C.situation(a, view), a end
local function pieceOf(sit, id) return sit.piece[id] end
local function rate(sit, pid, oid)
  local r, travel, risk = sit.adapter.rate(sit.piece[pid], sit.objective[oid], sit, nil)
  return r, travel, risk
end

-- Target of Opportunity: the Rebel graph ----------------------------------------------------------------------------
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan', 'fenn'})
  local sit = situation('rebel', rebelView(m))
  for _,id in ipairs({'interact:terminal', 'open:cell-door', 'destroy:archive-door', 'destroy:data-core'}) do
    yes(sit.objective[id], 'Target of Opportunity has objective '..id)
  end
  local term, cell, door, core = sit.objective['interact:terminal'], sit.objective['open:cell-door'],
    sit.objective['destroy:archive-door'], sit.objective['destroy:data-core']
  -- the chain: terminal test, then the Cell door (unlocked by the test, then opened), then the Archive door, then the core
  eq(term.kind, 'interact'); eq(term.unlocks, 'cell-door', 'the terminal test unlocks the Cell door')
  yes(has(cell.needs, 'interact:terminal'), 'the Cell door needs the terminal test first')
  yes(has(core.needs, 'destroy:archive-door'), 'the data core needs the Archive door first')
  eq(core.value, S.DEFAULTS.ending, 'the core is the ending')
  -- the Saboteurs behind the Cell door are an enabler on the Archive door
  local boost = nil
  for _,e in ipairs(cell.enables or {}) do if e.objective=='destroy:archive-door' then boost = e end end
  yes(boost and boost.add>0, 'opening the Cell door adds the Saboteurs\' work to the Archive door')
  yes(has(cell.frees, 'saboteur-1') and has(cell.frees, 'saboteur-2'), 'the Cell door frees both Saboteurs')
  -- rates from IAEval: no hero hurts the door, the tech heroes pass the test more often than Gaarkhan
  for _,h in ipairs({'jyn', 'gaarkhan', 'fenn'}) do
    eq(rate(sit, h, 'destroy:archive-door'), 0, h..' does nothing to the Archive door with starting gear')
    yes(rate(sit, h, 'destroy:data-core')>0, h..' can hurt the data core')
  end
  yes(rate(sit, 'jyn', 'interact:terminal')>rate(sit, 'gaarkhan', 'interact:terminal'), 'Jyn passes the terminal test more often')
  yes(rate(sit, 'jyn', 'interact:terminal')>0)
  local _, travel = rate(sit, 'jyn', 'interact:terminal')
  yes(travel>0 and travel<5, 'the terminal is a walk away, in activations: '..tostring(travel))
  -- the chain for the Rebel ending, in order, and reachable
  local chain = sit.features.chains['core-destroyed']
  yes(chain, 'a chain for the Rebel ending')
  eq(table.concat(chain.steps, ' '), 'interact:terminal open:cell-door destroy:archive-door destroy:data-core')
  yes(chain.reachable, 'the chain is reachable: '..tostring(chain.why))
  -- the clock: round 1 of 6
  eq(sit.clock.now, 1); eq(sit.clock.left, 6)
  -- the Imperial ending's figures are not the Rebels' pieces; the Saboteurs are not pieces until freed
  yes(pieceOf(sit, 'jyn') and pieceOf(sit, 'jyn').profile, 'pieces carry IARoles profiles')
  eq(pieceOf(sit, 'saboteur-1'), nil, 'a neutral captive is no piece')
  eq(pieceOf(sit, 'officer'), nil)
  -- with the Saboteurs freed, they are pieces whose rate on the door is above 0
  T.setSide(m.s, 'saboteur-1', 'rebel'); T.setSide(m.s, 'saboteur-2', 'rebel'); m.s.doors['cell-door'].open = true
  local freed = situation('rebel', rebelView(m))
  yes(pieceOf(freed, 'saboteur-1'), 'a freed Saboteur is a piece')
  yes(rate(freed, 'saboteur-1', 'destroy:archive-door')>0, 'a Saboteur hurts the Archive door')
  eq(rate(freed, 'jyn', 'destroy:archive-door'), 0, 'Jyn still does not')
  local cellNow = freed.objective['open:cell-door']
  yes(cellNow==nil or cellNow.progress==1, 'the Cell door is open: done, or no longer a step')
  local chainNow = freed.features.chains['core-destroyed']
  eq(table.concat(chainNow.steps, ' '), 'destroy:archive-door destroy:data-core', 'what is left of the chain')
end

-- Target of Opportunity: the plan the core makes from it ---------------------------------------------------------------
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan', 'fenn'})
  local a = S.adapter('rebel')
  local t0 = clock()
  local d = C.decide(a, rebelView(m), nil, nil)
  local took = clock()-t0
  yes(d.plan, 'a plan')
  eq(d.plan.goal, 'destroy:data-core', 'the goal is the data core')
  eq(d.plan.steps[1], 'interact:terminal', 'the first step is the terminal')
  eq(d.plan.steps[2], 'open:cell-door', 'then the Cell')
  -- the first piece to act works the terminal; nobody is sent to kill. (Here Gaarkhan holds the Heroic second
  -- activation, which nearly evens his chance a round with Jyn's.)
  local first = d.plan.assign[d.plan.order[1]]
  eq(first.target, 'interact:terminal', 'the first to act works the terminal')
  for _,t in ipairs(d.plan.tasks) do
    yes(t.task~='hunt' and not tostring(t.target):find('^hunt:'), 'no kill task: '..t.piece..' '..t.task..' '..tostring(t.target))
  end
  print(string.format('Target of Opportunity plan: %s; first %s on %s; decide %.2f s', table.concat(d.plan.steps, ', '),
    d.plan.order[1], first.target, took))
  for _,l in ipairs(StrategyExplain.lines(d.plan.why)) do print('  '..l) end
  -- with one activation each, the terminal goes to the hero with the best tech dice
  local even = match('target-of-opportunity', {'jyn', 'gaarkhan', 'fenn'}, 1, 1)
  local d2 = C.decide(S.adapter('rebel'), rebelView(even), nil, nil)
  eq(d2.plan.steps[1], 'interact:terminal')
  eq(d2.plan.assign.jyn.target, 'interact:terminal', 'Jyn, with the best tech dice of the three, takes the terminal')
end

-- Every Core mission: both sides' graphs, from their own views ------------------------------------------------------
do
  local unreachable, hiddenReport = {}, {}
  for _,id in ipairs(IDS) do
    local m = match(id)
    local rv = rebelView(m)
    local rs = situation('rebel', rv)
    yes(#rs.pieces>0, id..': Rebel pieces')
    yes(#rs.objectives>0, id..': Rebel objectives')
    -- every Rebel ending the Rebels know of has a chain, reachable now
    for _,e in ipairs(rv.endings) do
      if e.winner=='rebel' then
        local ch = rs.features.chains[e.id]
        yes(ch, id..': a chain for Rebel ending '..e.id)
        yes(rs.objective[ch.goal], id..': the chain\'s goal is an objective')
        if not ch.reachable then unreachable[#unreachable+1] = id..'/'..e.id..': '..tostring(ch.why) end
      end
    end
    -- templates name only objectives that exist
    for _,tpl in ipairs(rs.adapter.templates(rs)) do
      yes(rs.objective[tpl.goal], id..': template '..tpl.id..' has its goal')
    end
    -- the Empire's graph, from the Imperial view
    local iv = S.imperialView(m)
    local is = situation('imperial', iv)
    yes(#is.pieces>0, id..': Imperial pieces')
    for _,e in ipairs(iv.endings) do
      if e.winner=='imperial' then
        local ch = is.features.chains[e.id]
        yes(ch and is.objective[ch.goal], id..': an Imperial goal for ending '..e.id)
      end
    end
    -- protect: what the Rebels must reach is something the Empire guards
    local rebelPlaces = 0
    for name,ch in pairs(rs.features.chains) do
      for _,sid in ipairs(ch.steps or {}) do
        local k = rs.objective[sid] and rs.objective[sid].kind
        if k and k~='hold' and k~='all' then rebelPlaces = rebelPlaces+1 end
      end
    end
    local protects = 0
    for _,o in ipairs(is.objectives) do if o.kind=='protect' then protects = protects+1 end end
    if rebelPlaces>0 then yes(protects>0, id..': the Empire guards what the Rebels need') end
    if iv.goals.roundLimit then yes(is.objective['hold'], id..': hold the clock') end
    if iv.goals.woundAll then yes(is.objective['wound-all'], id..': wound every hero') end
    -- the Imperial-only part is exposed as the view holds it, and only on the Imperial side
    yes(is.features.gm and is.features.gm.reserved, id..': the GM part on the Imperial side')
    eq(rs.features.gm, nil, id..': no GM part on the Rebel side')
    -- hidden Rebel endings: once revealed, the graph names them (reachable or not, and why)
    for _,e in ipairs(m.mission.endings) do
      if e.winner=='rebel' and e.hidden then
        m.tracker.revealed[e.id] = true
        local rs2 = situation('rebel', rebelView(m))
        local ch = rs2.features.chains[e.id]
        yes(ch and rs2.objective[ch.goal], id..': revealed ending '..e.id..' has a goal')
        hiddenReport[#hiddenReport+1] = id..'/'..e.id..(ch.reachable and ' reachable' or ' not yet: '..tostring(ch.why))
        m.tracker.revealed[e.id] = nil
      end
    end
  end
  if #unreachable>0 then error('Rebel endings with no reachable chain:\n  '..table.concat(unreachable, '\n  ')) end
  print('Hidden Rebel endings once revealed:')
  for _,l in ipairs(hiddenReport) do print('  '..l) end
end

-- Separation: the Rebel situation is built from the Rebel view alone -----------------------------------------------
local function tablesOf(v, seen)
  seen = seen or {}
  if type(v)~='table' or seen[v] then return seen end
  seen[v] = true
  for k,x in pairs(v) do tablesOf(k, seen); tablesOf(x, seen) end
  return seen
end
local function stringsOf(v, out, seen)
  out, seen = out or {}, seen or {}
  if type(v)=='string' then out[#out+1] = v return out end
  if type(v)~='table' or seen[v] then return out end
  seen[v] = true
  for k,x in pairs(v) do stringsOf(k, out, seen); stringsOf(x, out, seen) end
  return out
end
local function boom(name) return function() error('read during the Rebel situation: '..name, 2) end end
-- Every field of t moved aside, so any read of t raises; put back by the returned function.
local function trapTable(t, name)
  local saved = {}
  for k,v in pairs(t) do saved[k] = v end
  for k in pairs(saved) do t[k] = nil end
  setmetatable(t, {__index=boom(name), __newindex=boom(name), __pairs=boom(name)})
  return function() setmetatable(t, nil); for k,v in pairs(saved) do t[k] = v end end
end
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan', 'fenn'})
  local MARK = 'MARKER-hidden-event-7d1'
  m.tracker.mission.events[3].text = m.tracker.mission.events[3].text..' '..MARK
  local rv = rebelView(m)
  local secrets = {}
  for t in pairs(tablesOf(m.reserve)) do secrets[t] = true end
  for t in pairs(tablesOf(m.tracker.mission.events)) do secrets[t] = true end
  for t in pairs(tablesOf(m.secret.imperial)) do secrets[t] = true end
  local liveState, liveTracker = tablesOf(m.s), tablesOf(m.tracker)
  -- the live state, the tracker and the match's secrets all raise on any read while the Rebel situation builds and plans
  local restore = {trapTable(m.s, 'the live state'), trapTable(m.tracker, 'the tracker'), trapTable(m.secret, 'the match secrets')}
  local imperialMemo = E.swapMemo('imperial', setmetatable({}, {__index=boom('the Imperial memo')}))
  local planMemo = E.swapMemo('plan-imperial', setmetatable({}, {__index=boom('the Imperial planner memo')}))
  local ok, a, sit, plan = pcall(function()
    local ad = S.adapter('rebel')
    local st = C.situation(ad, rv)
    local d = C.decide(ad, rv, nil, nil)
    return ad, st, d.plan
  end)
  E.swapMemo('imperial', imperialMemo); E.swapMemo('plan-imperial', planMemo)
  for i=#restore,1,-1 do restore[i]() end
  yes(ok, tostring(a))
  -- the public, unchanging data a copy may share: the map and the unit cards
  local shared = tablesOf(m.s.map)
  for _,u in pairs(T.UNITS) do tablesOf(u, shared) end
  for _,id in ipairs(m.s.order) do tablesOf(m.s.figures[id].unit, shared) end
  for t in pairs(tablesOf({sit, plan})) do
    yes(not secrets[t], 'an Imperial secret reached the Rebel situation')
    yes(not liveState[t] or shared[t], 'a live state table reached the Rebel situation')
    yes(not liveTracker[t] or shared[t], 'a tracker table reached the Rebel situation')
  end
  for _,str in ipairs(stringsOf({sit, plan})) do yes(not str:find(MARK, 1, true), 'a hidden event\'s words reached the Rebel situation') end
  -- no Imperial-only field anywhere in it
  local function noKey(v, seen)
    seen = seen or {}
    if type(v)~='table' or seen[v] then return end
    seen[v] = true
    for k,x in pairs(v) do
      yes(k~='reserved' and k~='events' and k~='hand' and k~='gm', 'Imperial-only field '..tostring(k)..' in the Rebel situation')
      noKey(x, seen)
    end
  end
  noKey(sit.features); noKey(sit.objectives); noKey(sit.pieces)
  -- the Imperial situation holds the GM's part, and the marked event is in it
  local is = situation('imperial', S.imperialView(m))
  local found = false
  for _,e in ipairs(is.features.gm.events) do if e.text:find(MARK, 1, true) then found = true end end
  yes(found, 'the Imperial side sees its hidden event')
  eq(is.features.gm.reserved[1], 'royalGuard', 'and its reserved group')
  -- the two sides' planners use their own IAEval memos
  yes(E.memoOf('plan-rebel') and E.memoOf('plan-imperial') and E.memoOf('plan-rebel')~=E.memoOf('plan-imperial'),
    'each side plans in its own memo')
end

-- The rest of the adapter: cover, observe, steer --------------------------------------------------------------------
do
  local m = match('target-of-opportunity', {'jyn', 'gaarkhan', 'fenn'})
  local sit, a = situation('rebel', rebelView(m))
  local share, own = a.cover(sit.piece.gaarkhan, {task='screen', target='jyn'}, sit)
  yes(share>0 and share<=1, 'Gaarkhan screening Jyn takes a share of her risk')
  yes(own>=0)
  local shareJ = a.cover(sit.piece.jyn, {task='screen', target='gaarkhan'}, sit)
  yes(share>shareJ, 'a tank screens better than a runner')
  a.observe({kind='attack', by='stormtrooper-1', target='jyn', damage=2, round=1})
  a.observe({kind='attack', by='x', hidden={reserved={'royalGuard'}}})
  eq(#a.facts(), 1, 'only public facts are kept, and a fact with hidden fields is refused')
  eq(a.steer({piece='jyn', task='work', target='interact:terminal'}, {type='move'}, 3), 0, 'steer is a stub until S4')
end

-- Timing: the largest Core mission, both sides ---------------------------------------------------------------------
do
  local biggest, size = nil, -1
  for _,id in ipairs(IDS) do
    local g = IAMap.maps[IAMissions[id].map.grid]
    local n = 0
    for _,row in ipairs(g and g.rows or {}) do for c in row:gmatch('[^ ]') do if c~=' ' then n = n+1 end end end
    if n>size then biggest, size = id, n end
  end
  local m = match(biggest)
  local rv, iv = rebelView(m), S.imperialView(m)
  local worst = {rebel=0, imperial=0, plan=0, imperialPlan=0}
  for _=1,3 do
    local t0 = clock()
    situation('rebel', rv)
    worst.rebel = math.max(worst.rebel, clock()-t0)
    t0 = clock()
    situation('imperial', iv)
    worst.imperial = math.max(worst.imperial, clock()-t0)
    t0 = clock()
    C.decide(S.adapter('rebel'), rv, nil, nil)
    worst.plan = math.max(worst.plan, clock()-t0)
    t0 = clock()
    C.decide(S.adapter('imperial'), iv, nil, nil)
    worst.imperialPlan = math.max(worst.imperialPlan, clock()-t0)
  end
  print(string.format('Largest Core mission %s (%d grid cells): situation Rebel %.2f s, Imperial %.2f s; plan Rebel %.2f s, Imperial %.2f s (worst of three)',
    biggest, size, worst.rebel, worst.imperial, worst.plan, worst.imperialPlan))
  yes(worst.rebel<1 and worst.imperial<1, 'a situation builds well under the 2 s planning budget')
  yes(worst.plan<2 and worst.imperialPlan<2, 'a whole plan within the 2 s budget')
end

print('Imperial Assault situation tests passed')

-- Checks on the shared strategy core (tts/strategy/core.lua and explain.lua), phase S1 of docs/strategy.md: plan
-- search, evaluation with the clock, re-planning with a switch margin, intents for the floor and explanation parts,
-- all on toy games written here. No game's files are loaded.
-- src/run-lua.js passes the files in tts/strategy/files.json as arguments, in order; run by hand, it loads the two.
local files = {...}
if #files==0 then files = {'tts/strategy/core.lua', 'tts/strategy/explain.lua'} end
for _,file in ipairs(files) do dofile(file) end
local S, X = StrategyCore, StrategyExplain
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function deepEq(a, b, path)
  path = path or 'plan'
  if type(a)~=type(b) then return false, path..': '..type(a)..' ~= '..type(b) end
  if type(a)~='table' then
    if a==b or (a~=a and b~=b) then return true end
    return false, path..': '..tostring(a)..' ~= '..tostring(b)
  end
  for k,v in pairs(a) do local ok, why = deepEq(v, b[k], path..'.'..tostring(k)) if not ok then return false, why end end
  for k in pairs(b) do if a[k]==nil then return false, path..'.'..tostring(k)..' missing' end end
  return true
end

-- A toy adapter: the whole contract, driven by a plain table view. ---------------------------------------------------
local function toy(templates)
  local A = {seen = {}}
  function A.pieces(view) return view.pieces end
  function A.objectives(view) return view.objectives end
  function A.features(view) return view.features or {} end
  function A.clock(view) return view.clock end
  -- Progress per activation once there; activations to get there (from where it stands, or from another objective);
  -- expected loss per round while on it.
  function A.rate(piece, objective, situation, from)
    local travel = 0
    if from~=nil then travel = situation.view.move or 0 else travel = (piece.travel or {})[objective.id] or 0 end
    return (piece.rates or {})[objective.id] or 0, travel, (piece.risk or {})[objective.id] or 0
  end
  A.templates = templates
  function A.steer(intent, option, score) if option.target==intent.target then return intent.weight*2 end return 0 end
  function A.observe(fact) A.seen[#A.seen+1] = fact end
  function A.cover(piece, task, situation) return piece.cover or 0, 0 end
  function A.explain(plan, situation) return {unknown = situation.view.unknown} end
  return A
end

-- The vault: the data core needs the vault door, which nobody can hurt; the Cell is an enabler that frees allies who
-- break the door. The Cell and the door score nothing on their own. The supply crate is near and worth a little now.
local function vault(left, extra)
  extra = extra or {}
  local view = {
    move = 0.5,
    clock = {now = 1, left = left},
    unknown = extra.unknown,
    pieces = {
      {id='tess', name='Tess', rates={cell=0.5, door=0, core=0.3, crate=0.25}, risk={cell=extra.danger or 0}},
      {id='bruno', name='Bruno', rates={cell=0.1, door=0, core=0.5, crate=0.25}, cover=0.9},
      {id='sky', name='Sky', rates={cell=0.1, door=0, core=0.3, crate=0.5}},
    },
    objectives = {
      {id='cell', name='the Cell', value=0, enables={{objective='door', add=0.5}}},
      {id='door', name='the vault door', value=0},
      {id='core', name='the data core', value=10, needs={'door'}},
      {id='crate', name='the supply crate', value=3},
    },
  }
  return view
end
local vaultTemplates = {
  {id='rush', name='rush the core', goal='core'},
  {id='enable', name='free the allies, then the core', goal='core', with={'cell'}},
  {id='crate', name='take the crate', goal='crate'},
}
local A = toy(vaultTemplates)

-- Settings: named weights merged over the defaults and checked. --------------------------------------------------------
do
  local set = S.settings({})
  for k,v in pairs(S.DEFAULTS) do eq(set[k], v, 'default '..k) end
  assert(set~=S.DEFAULTS, 'settings are a copy')
  eq(S.settings({switchMargin=0.25}).switchMargin, 0.25, 'a stored weight is used')
  eq(S.settings(nil).tempo, S.DEFAULTS.tempo, 'no stored settings: the defaults')
  local bad, why = S.settings({nonsense=1})
  eq(bad, nil, 'an unknown name is refused'); assert(string.find(why, 'unknown setting nonsense', 1, true), why)
  bad, why = S.settings({tempo=-1}); eq(bad, nil, 'a negative weight is refused'); assert(string.find(why, 'tempo', 1, true), why)
  bad = S.settings({tempo='high'}); eq(bad, nil, 'a weight that is not a number is refused')
  bad = S.settings({tempo=0/0}); eq(bad, nil, 'NaN is refused')
  bad, why = S.settings({passes=2.5}); eq(bad, nil, 'passes must be whole'); assert(string.find(why, 'whole', 1, true), why)
  bad = S.settings({horizon=0}); eq(bad, nil, 'the horizon is at least a round')
  bad = S.settings({chanceSlope=0}); eq(bad, nil, 'the chance curve needs a slope')
end

-- Acceptance 1: a two-step objective whose first step scores nothing alone is planned first. ---------------------------
do
  local r = S.decide(A, vault(8), nil, nil)
  local p = r.plan
  assert(p, 'a plan for the vault')
  eq(r.why, 'new', 'the first plan is new'); eq(p.madeAt, 1, 'revision 1')
  eq(p.id, 'enable', 'the plan frees the allies first'); eq(p.goal, 'core', 'the goal is the data core')
  eq(p.steps[1], 'cell', 'the Cell is the first step'); eq(p.steps[#p.steps], 'core', 'the core is the last step')
  eq(p.assign.tess.task, 'enable', 'Tess enables'); eq(p.assign.tess.target, 'cell', 'Tess goes for the Cell')
  assert(p.expect.finish<8, 'it finishes inside the clock: '..p.expect.finish)
  assert(p.expect.chance>0.9, 'and is likely to: '..p.expect.chance)
  -- The rush (the door with no enabler) and the crate are still candidates, ranked below.
  local plans = S.plans(A, S.situation(A, vault(8)))
  eq(#plans, 3, 'one candidate per template'); eq(plans[1].id, 'enable')
  local rush = nil
  for _,q in ipairs(plans) do if q.id=='rush' then rush = q end end
  eq(rush.expect.chance, 0, 'nobody can break the door unaided, so the rush never finishes')
  -- Intents for the floor, one per piece in piece order, and the steering term through the adapter.
  local intents = S.intents(p)
  eq(#intents, 3, 'an intent per piece'); eq(intents[1].piece, 'tess'); eq(intents[1].task, 'enable'); eq(intents[1].target, 'cell')
  eq(intents[1].weight, S.DEFAULTS.intent, 'a working intent carries the intent weight')
  assert(type(intents[1].because)=='string', 'each intent says why')
  eq(S.steer(A, intents, 'tess', {target='cell'}, 5), 5+2*S.DEFAULTS.intent, 'the floor gains the term for the planned target')
  eq(S.steer(A, intents, 'tess', {target='crate'}, 5), 5, 'and nothing for another one')
  eq(S.steer(A, intents, 'nobody', {target='cell'}, 5), 5, 'a piece with no intent keeps its score')
  -- Facts reach the adapter's opponent model.
  S.observe(A, {kind='attack', by='stormtrooper'})
  eq(#A.seen, 1, 'observe passes the fact on'); eq(A.seen[1].by, 'stormtrooper')
end

-- Acceptance 2: with too few rounds left, the plan switches to the faster objective. ---------------------------------
do
  local long = S.decide(A, vault(8), nil, nil).plan
  local short = S.decide(A, vault(2), nil, nil).plan
  eq(long.goal, 'core', 'eight rounds: the core'); eq(short.goal, 'crate', 'two rounds: the crate')
  -- Re-planning on the clock: the long plan is current and the margin goes negative.
  local r = S.decide(A, vault(2), long, {{kind='deadline'}})
  eq(r.plan.goal, 'crate', 'the deadline trigger moves the plan to the crate'); eq(r.why, 'better'); eq(r.changed, true)
  eq(r.plan.madeAt, long.madeAt+1, 'a changed plan is the next revision')
  -- An objective's own deadline counts like the clock.
  local view = vault(8); view.objectives[3].deadline = 2
  eq(S.decide(A, view, nil, nil).plan.goal, 'crate', 'the core due by round 2: the crate')
end

-- Acceptance 3: a 3% better plan doesn't replace the current one; a breaking trigger does. --------------------------
do
  local twinTemplates = {{id='goA', goal='a'}, {id='goB', goal='b'}}
  local T = toy(twinTemplates)
  local function twin(valueB, impossibleA)
    return {clock={now=1, left=6}, pieces={
      {id='p1', rates={a=0.5, b=0.5}}, {id='p2', rates={a=0.5, b=0.5}},
    }, objectives={
      {id='a', name='the north terminal', value=10, impossible=impossibleA},
      {id='b', name='the south terminal', value=valueB},
    }}
  end
  local current = S.decide(T, twin(10), nil, nil).plan
  eq(current.id, 'goA', 'equal plans: the first template')
  local plans = S.plans(T, S.situation(T, twin(10.3)))
  eq(plans[1].id, 'goB', 'B is now the better plan')
  local ratio = plans[1].score/plans[2].score
  assert(ratio>1.01 and ratio<1.05, 'and about 3% better: '..ratio)
  local r = S.decide(T, twin(10.3), current, {{kind='progress', objective='b'}})
  eq(r.plan.id, 'goA', 'a 3% better plan does not replace the current one'); eq(r.why, 'kept'); eq(r.changed, false)
  eq(r.plan.madeAt, current.madeAt, 'a kept plan keeps its revision')
  r = S.decide(T, twin(13), current, {{kind='progress', objective='b'}})
  eq(r.plan.id, 'goB', 'a 30% better plan does'); eq(r.why, 'better')
  r = S.decide(T, twin(10.3), current, {{kind='piece', piece='p1', breaks=true}})
  eq(r.plan.id, 'goB', 'a breaking trigger re-plans at once'); eq(r.why, 'broken')
  r = S.decide(T, twin(10.3, true), current, {{kind='progress', objective='a'}})
  eq(r.plan.id, 'goB', 'the current step made impossible breaks the plan'); eq(r.why, 'broken'); eq(r.reason, 'step')
  local gone = twin(10.3); table.remove(gone.pieces, 2)
  r = S.decide(T, gone, current, {{kind='piece', piece='p2'}})
  eq(r.why, 'broken', 'an assigned piece defeated breaks the plan'); eq(r.reason, 'piece')
  r = S.decide(T, twin(10.3), current, {{kind='round'}}, S.settings({switchMargin=0}))
  eq(r.plan.id, 'goB', 'with no switch margin, any better plan replaces it')
end

-- Acceptance 4: the bottleneck step gets the piece with the best rate. -------------------------------------------------
do
  -- The exit needs both keys. Key A is half done, key B is untouched: B is the bottleneck. Ace is good at both, Bea
  -- only at A. Taking the steps in order would send Ace to A.
  local K = toy({{id='out', goal='exit'}})
  local view = {move = 1, clock = {now=1, left=6}, pieces = {
    {id='ace', name='Ace', rates={keyA=0.5, keyB=0.5, exit=1}},
    {id='bea', name='Bea', rates={keyA=0.4, keyB=0.2, exit=1}},
  }, objectives = {
    {id='keyA', name='the red key', value=0, progress=0.5},
    {id='keyB', name='the blue key', value=0},
    {id='exit', name='the exit', value=10, needs={'keyA', 'keyB'}},
  }}
  local p = S.decide(K, view, nil, nil).plan
  eq(p.assign.ace.target, 'keyB', 'Ace, the best rate, takes the bottleneck')
  eq(p.assign.bea.target, 'keyA', 'Bea takes the other key')
  eq(p.tasks[1].because, 'bottleneck', 'and says why')
  local swapped = S.plans(K, S.situation(K, view))[1]
  assert(swapped.expect.finish<4.5, 'the exit in about 4 rounds: '..swapped.expect.finish)
end

-- Support, teammates and risk. ------------------------------------------------------------------------------------------
do
  -- Tess is shot at while she works the Cell; Bruno adds little there and can screen her.
  local Z = toy({
    {id='enable', goal='core', with={'cell'}},
    {id='enableScreened', goal='core', with={'cell'}, support={{task='screen', target='tess'}}},
  })
  local p = S.decide(Z, vault(8, {danger=2}), nil, nil).plan
  eq(p.id, 'enableScreened', 'the screened plan wins while Tess is in danger')
  eq(p.assign.bruno.task, 'screen', 'Bruno screens'); eq(p.assign.bruno.target, 'tess', 'Tess')
  eq(S.intents(p)[2].weight, S.DEFAULTS.supportIntent, 'a support intent carries its own weight')
  local calm = S.decide(Z, vault(8), nil, nil).plan
  assert(calm.assign.bruno.task~='screen', 'nobody screens when nobody is in danger')
  -- A teammate states an intent: Sky's player takes the crate. The plan fixes it and plans the rest around it.
  local current = S.decide(A, vault(8), nil, nil).plan
  local r = S.decide(A, vault(8), current, {{kind='intent', piece='sky', task='work', target='crate'}})
  eq(r.plan.assign.sky.target, 'crate', 'Sky keeps the crate'); eq(r.plan.goal, 'core', 'the rest still go for the core')
  eq(r.why, 'broken', 'a stated intent that differs from the plan re-plans'); eq(r.reason, 'intent')
  local sky = nil
  for _,t in ipairs(r.plan.tasks) do if t.piece=='sky' then sky = t end end
  eq(sky.because, 'fixed', 'a stated task is marked as the teammate\'s')
  local again = S.decide(A, vault(8), r.plan, {{kind='round'}})
  eq(again.plan.assign.sky.target, 'crate', 'and stays fixed next round'); eq(again.why, 'kept')
end

-- Determinism: the same input gives the same plan, and nothing draws a random number. ---------------------------------
do
  local random, randomseed = math.random, math.randomseed
  math.random = function() error('the strategy core drew a random number') end
  math.randomseed = math.random
  local a = S.decide(A, vault(8, {danger=1}), nil, nil).plan
  local b = S.decide(A, vault(8, {danger=1}), nil, nil).plan
  local ok, why = deepEq(a, b)
  assert(ok, 'the same input gives the same plan: '..tostring(why))
  local c = S.decide(A, vault(8, {danger=1}), a, {{kind='round'}}).plan
  ok, why = deepEq(a, c)
  assert(ok, 're-checking an unchanged position keeps the same plan: '..tostring(why))
  math.random, math.randomseed = random, randomseed
end

-- An empty or missing plan: no intents, never an error. ----------------------------------------------------------------
do
  eq(#S.intents(nil), 0, 'no plan, no intents')
  eq(S.steer(A, nil, 'tess', {target='cell'}, 7), 7, 'no intents: the floor score stands')
  eq(S.steer(nil, {}, 'tess', {target='cell'}, 7), 7, 'no adapter: the floor score stands')
  eq(S.explain(nil), nil, 'no plan, no explanation')
  eq(#X.lines(nil), 0, 'no parts, no lines'); eq(X.summary(nil), '', 'no parts, no summary')
  local none = toy({})
  local r = S.decide(none, vault(8), nil, nil)
  eq(r.plan, nil, 'no templates, no plan'); eq(r.why, 'none'); eq(#S.intents(r.plan), 0)
  r = S.decide(A, {clock={now=1, left=8}, pieces={}, objectives={}}, nil, nil)
  eq(r.plan, nil, 'no pieces or objectives, no plan')
  r = S.decide({}, {}, nil, nil)
  eq(r.plan, nil, 'an adapter with no calls gives no plan')
  r = S.decide(A, vault(8), nil, nil)
  local stale = S.decide(none, vault(8), r.plan, {{kind='round'}})
  eq(stale.plan, nil, 'a current plan with nothing to plan any more is dropped'); eq(stale.why, 'none')
  local done = vault(8); done.objectives[3].progress = 1; done.objectives[4].progress = 1
  eq(S.decide(A, done, nil, nil).plan, nil, 'every goal already reached: no plan')
end

-- Explanation parts and their words. ---------------------------------------------------------------------------------
do
  local p = S.decide(A, vault(8, {unknown={'the allies\' Overload'}}), nil, nil).plan
  local parts = S.explain(p)
  eq(parts.goal.id, 'core'); eq(parts.goal.name, 'the data core')
  eq(parts.step.id, 'cell', 'the current step'); eq(parts.step.task, 'enable')
  eq(#parts.who, 3, 'who does what'); eq(parts.who[1].name, 'Tess'); eq(parts.who[1].targetName, 'the Cell')
  eq(parts.clock.left, 8); assert(parts.clock.need>0 and parts.clock.need<8, 'rounds needed')
  eq(parts.unknown[1], 'the allies\' Overload', 'what the adapter does not count is carried')
  local lines = X.lines(parts)
  eq(lines[1], 'Plan: the data core. First the Cell, then the vault door.')
  local found = {}
  for _,line in ipairs(lines) do
    assert(#line<=100, 'a short line: '..line)
    assert(not string.find(line, '\226\128\148', 1, true) and not string.find(line, '\226\128\147', 1, true), 'no dashes: '..line)
    if string.find(line, '^Tess works on the Cell') then found.tess = true end
    if string.find(line, '^The Cell comes first: it speeds up the vault door%.$') then found.enabler = true end
    if string.find(line, '^8 rounds left; about %d+ needed%.$') then found.clock = true end
    if line=='Not counted: the allies\' Overload.' then found.unknown = true end
  end
  assert(found.tess, 'a line for Tess'); assert(found.enabler, 'why the Cell comes first'); assert(found.clock, 'the clock')
  assert(found.unknown, 'what is not counted')
  local danger = S.explain(S.decide(A, vault(8, {danger=1}), nil, nil).plan)
  eq(danger.risk.piece, 'tess', 'the main risk is the piece most exposed')
  local hasRisk = false
  for _,line in ipairs(X.lines(danger)) do if line=='Main risk: Tess, the most exposed.' then hasRisk = true end end
  assert(hasRisk, 'the main risk is said')
  local short = S.explain(S.decide(A, vault(2), nil, nil).plan)
  eq(X.lines(short)[1], 'Plan: the supply crate.', 'a one-step plan')
  local summary = X.summary(parts)
  assert(string.find(summary, '^Plan: the data core%. ') and string.find(summary, '8 rounds left', 1, true), summary)
  eq(X.change(parts, short), 'Change of plan: the supply crate.', 'a change of goal')
  eq(X.change(parts, parts), nil, 'no change, nothing to say')
  local tight = S.explain(S.plans(A, S.situation(A, vault(2)))[2])
  local tightClock = nil
  for _,line in ipairs(X.lines(tight)) do if string.find(line, 'rounds left') then tightClock = line end end
  assert(tightClock and string.find(tightClock, 'may not finish', 1, true), 'a plan short of time says so: '..tostring(tightClock))
end

-- Performance: IA's largest case, approximated by 6 pieces and 8 objectives. ----------------------------------------
do
  local pieces, objectives, templates = {}, {}, {}
  for i=1,6 do
    local rates, risk, travel = {}, {}, {}
    for j=1,8 do
      rates['o'..j] = ((i*7+j*3)%10)/20
      risk['o'..j] = ((i+j)%4)/4
      travel['o'..j] = (i*j)%3
    end
    pieces[i] = {id='p'..i, name='Piece '..i, rates=rates, risk=risk, travel=travel, acts=(i%2)+1, cover=0.5}
  end
  for j=1,8 do
    local o = {id='o'..j, name='objective '..j, value=(j%3)*4, progress=((j%4)==0) and 0.25 or 0}
    if j>2 then o.needs = {'o'..(j-2)} end
    if j==2 or j==5 then o.enables = {{objective='o'..(j+2), add=0.3, factor=1.2}} end
    objectives[j] = o
  end
  for j=1,8 do templates[#templates+1] = {id='go'..j, goal='o'..j} end
  templates[#templates+1] = {id='enable4', goal='o4', with={'o2'}}
  templates[#templates+1] = {id='enable7', goal='o7', with={'o5'}}
  templates[#templates+1] = {id='enable8', goal='o8', with={'o2', 'o5'}}
  templates[#templates+1] = {id='screen8', goal='o8', with={'o5'}, support={{task='screen', target='p1'}, {task='screen', target='p2'}}}
  local P = toy(templates)
  local view = {move=1, clock={now=1, left=8}, pieces=pieces, objectives=objectives}
  local worst, total, runs = 0, 0, 3
  local plan = nil
  for _=1,runs do
    local t0 = os.clock()
    plan = S.decide(P, view, nil, nil).plan
    local spent = os.clock()-t0
    total = total+spent
    if spent>worst then worst = spent end
  end
  assert(plan, 'a plan for the large toy')
  local t0 = os.clock()
  local kept = S.decide(P, view, plan, {{kind='round'}})
  local replan = os.clock()-t0
  eq(kept.why, 'kept', 'an unchanged position keeps the plan')
  print(string.format('Strategy core timing: 6 pieces, 8 objectives, %d templates: plan %.0f ms (worst of %d %.0f ms), re-check %.0f ms',
    #templates, 1000*total/runs, runs, 1000*worst, 1000*replan))
  assert(worst<2, 'a plan within the 2 second budget: '..worst..' s')
end

-- Two weights S4's IA plans use, both off by default: stepTempo counts spare rounds on every step worth something, not
-- only the goal's; partial counts work done by the clock on a step that can't finish. ------------------------------
do
  local function assigned(plan, target)
    local n = 0
    for _,t in ipairs(plan.tasks) do if t.target==target then n = n+1 end end
    return n
  end
  -- the goal can't be finished; its first step either piece finishes alone, a round sooner with both
  local quick = {clock={now=1, left=6}, objectives={{id='a', name='the first step', value=5}, {id='g', name='the goal', value=100, needs={'a'}}},
    pieces={{id='p', rates={a=0.5}, risk={a=0.2}}, {id='q', rates={a=0.5}, risk={a=0.2}}}}
  local T1 = toy({{id='t', name='the goal', goal='g'}})
  eq(assigned(S.plans(T1, S.situation(T1, quick), S.settings({}))[1], 'a'), 1, 'by default a second piece adds only risk')
  eq(assigned(S.plans(T1, S.situation(T1, quick), S.settings({stepTempo=2}))[1], 'a'), 2, 'with stepTempo it joins to finish sooner')
  -- a step that can't be finished in time: worth nothing by default, worth its progress with partial
  local slow = {clock={now=1, left=6}, objectives={{id='d', name='the door', value=5}, {id='g', name='the goal', value=100, needs={'d'}}},
    pieces={{id='p', rates={d=0.05}, risk={d=0.1}}}}
  eq(assigned(S.plans(T1, S.situation(T1, slow), S.settings({}))[1], 'd'), 0, 'by default nobody works a step that won\'t finish')
  local plan = S.plans(T1, S.situation(T1, slow), S.settings({partial=3}))[1]
  eq(assigned(plan, 'd'), 1, 'with partial the progress it makes counts')
  assert(math.abs(plan.score-(3*5*0.3-0.1*6))<1e-6, 'partial: 3 x the value 5 x 0.3 done by the clock, less the risk: '..plan.score)
end

print('Strategy core tests passed')

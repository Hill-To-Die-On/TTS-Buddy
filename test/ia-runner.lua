-- Imperial Assault mission runner (tts/imperial-assault/runner): coverage of the mission format, and the runner's own
-- behaviour on small positions. The coverage half reads missions/FORMAT.md and every Core mission and fails on any
-- rule kind, effect, deploy destination or fact a condition waits for that the runner does not handle.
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
local R, T, M = IARunner, IATactics, IAMission

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end

-- What missions/FORMAT.md names, read by test/ia-runner.test.js and passed as arguments (Lua in the test runner has
-- no file access): rule kinds, effects, facts and deploy destinations, each a comma-separated list.
local function set(csv)
  local out = {}
  for w in tostring(csv or ''):gmatch('[^,]+') do out[w] = true end
  return out
end
local fromFormat = arg and arg[1]~=nil
local ruleKinds, effectKinds, factKinds, deployTo = set(arg and arg[1]), set(arg and arg[2]), set(arg and arg[3]), set(arg and arg[4])
if not fromFormat then
  -- Run on its own: the tracker's own tables stand in for FORMAT.md.
  for k in pairs(M.RULES) do ruleKinds[k] = true end
  for k in pairs(M.EFFECTS) do effectKinds[k] = true end
  for k in pairs(M.FACTS) do factKinds[k] = true end
  for _,k in ipairs({'point', 'points', 'choice', 'area', 'entrance', 'anywhere', 'near', 'each'}) do deployTo[k] = true end
end

do -- FORMAT.md names what the code knows, and the runner handles every one of them
  local n = 0
  for k in pairs(ruleKinds) do n = n+1; yes(M.RULES[k], 'FORMAT.md rule kind '..k..' is in IAMission.RULES'); yes(R.RULES[k], 'the runner handles the rule kind '..k) end
  yes(n>=19, 'FORMAT.md lists the rule kinds ('..n..')')
  for k in pairs(M.RULES) do yes(ruleKinds[k], 'IAMission.RULES kind '..k..' is in FORMAT.md'); yes(R.RULES[k], 'the runner handles the rule kind '..k) end
  n = 0
  for k in pairs(effectKinds) do n = n+1; yes(M.EFFECTS[k], 'FORMAT.md effect '..k..' is in IAMission.EFFECTS'); yes(R.EFFECTS[k], 'the runner handles the effect '..k) end
  yes(n>=40, 'FORMAT.md lists the effects ('..n..')')
  for k in pairs(M.EFFECTS) do yes(R.EFFECTS[k], 'the runner handles the effect '..k) end
  n = 0
  for k in pairs(factKinds) do n = n+1; yes(M.FACTS[k], 'FORMAT.md fact '..k..' is in IAMission.FACTS'); yes(R.REPORTS[k], 'the runner reports the fact '..k) end
  yes(n>=25, 'FORMAT.md lists the facts ('..n..')')
  for k in pairs(M.FACTS) do yes(R.REPORTS[k], 'the runner reports the fact '..k) end
  n = 0
  for k in pairs(deployTo) do n = n+1; yes(R.DEPLOY_TO[k], 'the runner deploys to '..k) end
  yes(n>=7, 'FORMAT.md lists the deploy destinations ('..n..')')
end

do -- every rule kind, effect, deploy destination, fact and predicate the Core missions use is handled
  local seen = {rules={}, effects={}, facts={}, predicates={}, to={}}
  local function predicate(p, where)
    if type(p)~='table' then return end
    for k,v in pairs(p) do
      if M.PREDICATES[k] then seen.predicates[k] = true end
      if k=='all' or k=='any' then for _,x in ipairs(v) do predicate(x, where) end end
      if k=='not' then predicate(v, where) end
    end
  end
  local function condition(c, where)
    if type(c)~='table' then return end
    if c.any then for _,x in ipairs(c.any) do condition(x, where) end return end
    if c.state then predicate(c.state, where) return end
    yes(R.REPORTS[c.on], where..': the runner reports '..tostring(c.on))
    seen.facts[c.on] = true
    if c['if'] then predicate(c['if'], where) end
    if c.sameRoundAs then condition(c.sameRoundAs, where) end
  end
  local function effects(list, where)
    for i,e in ipairs(list or {}) do
      local at = where..' effect '..i
      yes(R.EFFECTS[e.kind], at..': the runner handles the effect '..tostring(e.kind))
      seen.effects[e.kind] = true
      if e['if'] then predicate(e['if'], at) end
      if e.kind=='deploy' then
        for k in pairs(e.to or {}) do yes(R.DEPLOY_TO[k], at..': the runner deploys to '..k); seen.to[k] = true end
      end
      for _,o in ipairs(e.options or {}) do effects(o.effects, at..' option '..o.id) end
      effects(e.pass, at..' pass'); effects(e.fail, at..' fail')
      if e.kind=='roll' then effects(e.effects, at..' roll') end
    end
  end
  for _,id in ipairs(IDS) do
    local m = IAMissions[id]
    for _,r in ipairs(m.rules or {}) do
      if r.kind then yes(R.RULES[r.kind], id..' rule '..r.id..': the runner handles the rule kind '..r.kind); seen.rules[r.kind] = true end
      for _,k in ipairs({'unless', 'keepIf', 'if'}) do predicate(r[k], id..' rule '..r.id) end
    end
    effects(m.setup.effects, id..' setup')
    for _,e in ipairs(m.events or {}) do condition(e.when, id..' event '..e.id); effects(e.effects, id..' event '..e.id) end
    for _,e in ipairs(m.endings or {}) do condition(e.when, id..' ending '..e.id); effects(e.effects, id..' ending '..e.id) end
    effects(m.rewards, id..' rewards')
  end
  for k in pairs(seen.predicates) do yes(M.PREDICATES[k], 'the tracker knows the predicate '..k) end
  local count = 0
  for _ in pairs(seen.rules) do count = count+1 end
  yes(count>=18, 'the Core missions use most rule kinds ('..count..')')
end

-- The runner on the missions ------------------------------------------------------------------------------------------------
local function party(m, n)
  local out = {}
  for _,h in ipairs(m.setup.requiredHeroes or {}) do out[#out+1] = h end
  for _,h in ipairs({'fenn', 'gaarkhan', 'diala', 'jyn', 'mak', 'gideon'}) do
    local has = false
    for _,x in ipairs(out) do if x==h then has = true end end
    if not has and #out<(n or 3) then out[#out+1] = h end
  end
  return out
end
local function firstAnswer(d)
  local a = d.ask
  if a.kind=='choose' then return {id=a.effect.options[1].id} end
  if a.choices then return {id=a.choices[1].id} end
  if a.points then if a.kind=='threat' then return {actions={}} end return {point=a.points[1]} end
  if a.squares then return {square=a.squares[1]} end
  return {actions={}}
end
local function settleDecisions(r)
  for _=1,50 do
    local d = R.decision(r)
    if not d then return end
    assert(R.decide(r, firstAnswer(d)))
  end
end

do -- every Core mission sets up on the tactics state, legally, with decisions only a player can make waiting
  for _,id in ipairs(IDS) do
    local m = IAMissions[id]
    local r = R.new{mission=m, heroes=party(m), seed=5}
    eq(T.check(r.s), nil, id..': a legal state')
    settleDecisions(r)
    eq(T.check(r.s), nil, id..': a legal state once the setup decisions are made')
    yes(#R.legal(r)>0, id..': a first choice to make')
    -- the setup is shown to the table: every figure on the map placed
    local placed = {}
    for _,ev in ipairs(R.drain(r)) do if ev.kind=='placed' then placed[ev.figure] = true end end
    for _,fid in ipairs(r.s.order) do if r.s.figures[fid].alive then yes(placed[fid], id..': '..fid..' is placed on the table') end end
  end
end

do -- a mission that needs a hero refuses a party without them
  local ok, err = pcall(R.new, {mission=IAMissions['high-moon'], heroes={'fenn', 'gaarkhan'}})
  yes(not ok and tostring(err):find('jyn'), 'High Moon needs Jyn')
end

do -- setup: tokens dealt, figures under, mission figures, heroStarts, locks
  local r = R.new{mission=IAMissions['high-moon'], heroes={'jyn', 'fenn', 'diala'}, seed=1}
  eq(r.s.figures.jyn.x..','..r.s.figures.jyn.y, '1,7', 'High Moon: Jyn starts apart')
  eq(r.s.allow['bar-door'], false, 'High Moon: the bar door is locked')
  r = R.new{mission=IAMissions['the-spice-job'], heroes={'fenn', 'gaarkhan', 'diala'}, seed=1}
  local carried = 0
  for _,fid in ipairs(r.s.order) do for _ in pairs(r.s.figures[fid].carrying or {}) do carried = carried+1 end end
  eq(carried, 3, 'The Spice Job: three tokens under Imperial figures')
  yes(r.s.figures.chewbacca and r.s.figures.chewbacca.side=='rebel', 'The Spice Job: Chewbacca starts as a Rebel ally')
  r = R.new{mission=IAMissions['the-source'], heroes={'fenn', 'gaarkhan', 'diala'}, seed=1}
  yes(r.s.figures['captured-officer'] and r.s.figures['captured-officer'].side=='neutral', 'The Source: the captured officer stands on the map as a neutral figure')
  r = R.new{mission=IAMissions['drawn-in'], heroes={'fenn', 'gaarkhan', 'diala'}, seed=1}
  yes(type(r.s.allow['door'])~='nil' or next(r.lockedToRebel)~=nil, 'Drawn In: doors locked to the Rebels')
  for id in pairs(r.lockedToRebel) do yes(r.s.allow[id]~=nil, 'Drawn In: '..id..' shut to the Rebels in the tactics state') end
end

print('Imperial Assault mission runner tests passed')

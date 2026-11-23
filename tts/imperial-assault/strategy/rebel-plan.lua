-- Imperial Assault team plans (phase S4 of docs/strategy.md, sections 1.1 to 1.3 and 3): one planner per side, each
-- fed only its own side's view, making a plan with the shared core (StrategyCore) over the IA situation (IASituation).
-- Pure Lua 5.2 with no Tabletop Simulator calls and no random numbers. Needs StrategyCore and IASituation loaded first.
--
-- The Rebel planner is the S4 part: its plan reaches each Rebel Buddy seat as rv.team (IAView.rebel's opts.team), and
-- the floor (IARebel) adds the intent terms IASituation.steer gives. The Imperial planner is the same machine on the
-- Imperial view (IASituation.imperialView); in S4 its plan only reaches view.hidden.plan, steering nothing until S5.
--
-- IARebelPlan.settings(t) -> {core=, situation=}: StrategyCore's weights for IA plans (merged over IARebelPlan.CORE)
--   and IASituation's (merged over IASituation.DEFAULTS), checked; nil and why for an unknown name.
-- IARebelPlan.new(settings) -> the Rebel planner; IARebelPlan.planner(side, settings) -> a planner for either side:
--   {side=, adapter=, plan=, times={seconds per planning decision}, made=, round=, sig=}. Its IAEval work is done in the
--   memo 'plan-'..side (IASituation's adapter), so the two planners never share a cache.
-- IARebelPlan.update(planner, view) -> plan, changed: plans when there is no plan yet, at the start of each round and
--   when a trigger fires (an objective's progress moves: a door opens, a test passes, an object or figure falls, a token
--   moves; a piece is wounded, freed or lost), through StrategyCore.decide. Otherwise the current plan stands, so the
--   cost is paid between activations, not for every choice.
-- IARebelPlan.team(planner) -> a fresh plain copy of the plan for a seat: {side, id, name, goal, steps, order, madeAt,
--   round, expect={finish, chance}, intents={{piece, task, target, weight, because, kind, object, place, figures}},
--   why}. object is the objective's target (a door, terminal, token or object id), place its squares, figures the
--   figures a hunt names: what the floor needs to score an option against the intent without the planner's state.
-- Opponent reads (strategy S6, docs/strategy.md section 5): a planner may keep an opponent model, planner.opponent
--   (IAReads.forPlanner, fed only the public view; IAMatch.new{reads=true}). Without one, everything is as above. With
--   one, the Rebel planner's rates move by bounded factors (StrategyOpponent's bound, 0.2 by default):
--   a step the Empire is read as guarding ('protect:'..step in the reads' goingFor) is slower: rate over
--     StrategyOpponent.bias(model, 'protect:'..id), so the plan leans to the steps and pieces the Empire isn't closing on;
--   a hunt is faster by IARebelPlan.readFactor: 1 + bound times the share of its figures read low or alone.
--   The Imperial planner's reads are imperial-plan.lua's. Either way the read's leading objective and runner join the
--   re-plan signature, so a new read is a trigger.
-- IARebelPlan.readFactor(model, objective) -> the factor a hunt's rate is multiplied by (1 for anything else, or no model).
IARebelPlan = IARebelPlan or {}
local P = IARebelPlan

-- StrategyCore's weights for IA plans. risk and stepTempo differ from the core's defaults: a piece's risk is counted for
-- every round to the clock, so at the core's 1 a second piece never joins a step another could finish alone; and every
-- step's spare rounds count, so a plan that opens the Cell a round sooner is better even while the core it leads to is
-- out of reach (Target of Opportunity). Measured on 17 November 2026: with these the plan sends Jyn to the terminal and
-- Gaarkhan ahead to the Cell door; at the core's defaults Gaarkhan waits in reserve.
P.CORE = {risk=0.25, stepTempo=2, partial=3}

local function copy(v)
  if type(v)~='table' then return v end
  local out = {}
  for k,x in pairs(v) do out[k] = copy(x) end
  return out
end

function P.settings(t)
  t = t or {}
  for k in pairs(t) do if k~='core' and k~='situation' then return nil, 'unknown part '..tostring(k) end end
  local core = {}
  for k,v in pairs(P.CORE) do core[k] = v end
  for k,v in pairs(t.core or {}) do core[k] = v end
  local c, why = StrategyCore.settings(core)
  if not c then return nil, why end
  local s, why2 = IASituation.settings(t.situation)
  if not s then return nil, why2 end
  return {core=c, situation=s}
end

-- The reads' factor on a hunt: the share of its figures the reads mark low or alone, times the bound.
function P.readFactor(model, o)
  local r = model and model.reads
  if not r or type(o)~='table' or o.kind~='hunt' or type(o.figures)~='table' or #o.figures==0 then return 1 end
  local n = 0
  for _,fid in ipairs(o.figures) do
    local f = r.figures and r.figures[fid]
    if f and (f.low or f.isolated) then n = n+1 end
  end
  return 1+model.set.bound*n/#o.figures
end

-- The Rebel adapter with the reads' factors on its rates (none without a model).
local function withReads(base, p)
  local a = {}
  for k,v in pairs(base) do a[k] = v end
  a.rate = function(piece, o, sit, from)
    local rate, travel, risk = base.rate(piece, o, sit, from)
    local model = p.opponent
    if model and model.reads and type(rate)=='number' and type(o)=='table' then
      rate = rate*P.readFactor(model, o)/StrategyOpponent.bias(model, 'protect:'..tostring(o.id))
    end
    return rate, travel, risk
  end
  return a
end

function P.planner(side, settings)
  local set = settings or assert(P.settings())
  local p = {side=side, set=set, plan=nil, times={}, made=0}
  p.adapter = IASituation.adapter(side, set.situation)
  if side=='rebel' then p.adapter = withReads(p.adapter, p) end
  return p
end
function P.new(settings) return P.planner('rebel', settings) end

-- What has to change for a re-plan: the round, and the board's objective-bearing parts as the view holds them.
local function signature(view)
  local s = view.state or {}
  local parts = {'r'..tostring(view.round or s.round)}
  local ids = {}
  for id in pairs(s.doors or {}) do ids[#ids+1] = id end
  table.sort(ids)
  for _,id in ipairs(ids) do parts[#parts+1] = id..(s.doors[id].open and '+' or '-') end
  ids = {}
  for id in pairs(s.allow or {}) do ids[#ids+1] = id end
  table.sort(ids)
  for _,id in ipairs(ids) do
    local a = s.allow[id]
    local v = type(a)=='table' and (tostring(a.rebel)..tostring(a.imperial)) or tostring(a)
    parts[#parts+1] = 'a'..id..v
  end
  for _,id in ipairs(s.objectOrder or {}) do
    local o = s.objects[id]
    parts[#parts+1] = 'o'..id..(o.alive and tostring(o.damage or 0) or 'x')
  end
  ids = {}
  for id in pairs(s.tokens or {}) do ids[#ids+1] = id end
  table.sort(ids)
  for _,id in ipairs(ids) do
    local t = s.tokens[id]
    parts[#parts+1] = 't'..id..(t.active~=false and (tostring(t.x)..','..tostring(t.y)) or 'x')
  end
  for _,fid in ipairs(s.order or {}) do
    local f = s.figures[fid]
    local held = 0
    for _ in pairs(f.carrying or {}) do held = held+1 end
    parts[#parts+1] = 'f'..fid..(f.alive and 'a' or 'd')..tostring(f.side)..(f.wounded and 'w' or '')..held
  end
  ids = {}
  for id in pairs(view.done or {}) do ids[#ids+1] = tostring(id) end
  table.sort(ids)
  parts[#parts+1] = 'done:'..table.concat(ids, ',')
  ids = {}
  for id in pairs(view.ruleOn or {}) do ids[#ids+1] = tostring(id) end
  table.sort(ids)
  parts[#parts+1] = 'rules:'..table.concat(ids, ',')
  ids = {}
  for _,e in ipairs(view.endings or {}) do ids[#ids+1] = tostring(e.id)..(e.revealed and '!' or '') end
  parts[#parts+1] = 'endings:'..table.concat(ids, ',')
  return table.concat(parts, ';')
end
P.signature = signature

local function clock() return os.clock and os.clock() or 0 end

function P.update(p, view)
  local round = view.round or (view.state and view.state.round)
  local sig = signature(view)
  local r = p.opponent and p.opponent.reads
  if r then sig = sig..';reads:'..tostring(r.top)..','..tostring(r.runner) end
  if p.plan and p.sig==sig then return p.plan, false end
  local triggers = {}
  if p.plan then
    if p.round~=round then triggers[#triggers+1] = {kind='round'} else triggers[#triggers+1] = {kind='progress'} end
  end
  local t0 = clock()
  local d = StrategyCore.decide(p.adapter, view, p.plan, triggers, p.set.core)
  p.times[#p.times+1] = clock()-t0
  p.made = p.made+1
  p.plan, p.sig, p.round = d.plan, sig, round
  p.obj = p.adapter.read(view).obj
  p.why = d.why
  return p.plan, d.changed
end

-- The plan as a seat reads it: plain data, nothing of the planner's.
function P.team(p)
  local plan = p and p.plan
  if type(plan)~='table' then return nil end
  local obj = p.obj or {}
  local intents = {}
  for _,i in ipairs(StrategyCore.intents(plan, p.set.core)) do
    local o = obj[i.target]
    local out = {piece=i.piece, task=i.task, target=i.target, weight=i.weight, because=i.because}
    if o then
      out.kind, out.object = o.kind, o.target
      -- a way out that needs something nobody carries yet has no place to steer to: the core can't tell the piece
      -- that takes it from one waiting at the exit, and only the carrier may leave (the floor takes the carrier out)
      if o.place and not (o.kind=='escape' and o.takes) then out.place = copy(o.place) end
      if o.figures then out.figures = copy(o.figures) end
      if o.holders then out.figures = copy(o.holders) end
    end
    intents[#intents+1] = out
  end
  return {side=p.side, id=plan.id, name=plan.name, goal=plan.goal, steps=copy(plan.steps), order=copy(plan.order),
    madeAt=plan.madeAt, round=p.round, expect={finish=plan.expect and plan.expect.finish, chance=plan.expect and plan.expect.chance},
    intents=intents, why=copy(plan.why)}
end

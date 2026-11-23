-- Imperial Assault: the Imperial team plan (phase S5 of docs/strategy.md, sections 1.3, 3 and 4). The Empire's planner
-- is the same machine as the Rebels' (IARebelPlan.update and IARebelPlan.team over StrategyCore), on an adapter that
-- reads only IASituation.imperialView(match) and adds the Empire's own templates. Its plan reaches the Imperial player
-- as view.hidden.plan, and IAImperial (player/imperial.lua) adds IASituation.steer's terms for its own groups. Pure Lua
-- 5.2 with no Tabletop Simulator calls and no random numbers. Needs StrategyCore, IASituation and IARebelPlan first.
--
-- IAImperialPlan.settings(t) -> {core=, situation=, imperial=}: StrategyCore's weights (merged over
--   IAImperialPlan.CORE), IASituation's (over IASituation.DEFAULTS) and this file's (over IAImperialPlan.DEFAULTS),
--   checked; nil and why for an unknown name or a value out of range.
-- IAImperialPlan.adapter(settings) -> IASituation's Imperial adapter with these additions:
--   the clock      a piece of its own ('clock'), the only one that works the hold objective, at a rate that runs it
--                  out exactly at the round limit. Groups no longer make the hold surer by standing about: what
--                  raises it is what slows the Rebels (guards on their next steps, the runner hunted), through the
--                  enablers' factors. ("Hold the clock", tuned in S5; before, every group worked the hold at the
--                  clock's own rate, so a plan of six idle groups held six times faster.)
--   the race       the hold's deadline is when the Rebels would finish (IAImperialPlan.rebelFinish), so its chance
--                  is the Rebels' finish less the round limit; every other Imperial step must be done by then too.
--   the runner     hunt:runner, a hunt on the Rebels' runner (IAImperialPlan.runner), worth runner of an ending and
--                  raising the hold by runnerFactor once done.
--   templates      for each Imperial ending that is a hold or every hero wounded: 'hunt' (the runner first, with the
--                  guards on the Rebels' next steps). The base templates (hold, screen, focus, the Empire's own
--                  endings such as Breaking Point's caches and Under Siege's capture sites) stay.
-- IAImperialPlan.runner(ctx) -> figure id, why: the Rebels' runner as the Empire sees it, read from the Rebels'
--   situation the Imperial situation keeps (ctx.rebel, built from the Imperial view). why is 'carrying' (a Rebel figure
--   carries a mission token), 'escape' (nearest the way out once nothing is left to take) or 'next step' (the fewest
--   rounds to finish the Rebels' next step on their chains). nil when the Rebels have no piece that can work anything.
-- IAImperialPlan.rebelFinish(ctx) -> rounds from now, plan: when the Rebels' best plan would finish, as the Empire
--   reckons it from the same Rebel situation (math.huge when none finishes, or the Rebels only hold out).
-- IAImperialPlan.new(settings) -> the Imperial planner: {side='imperial', adapter=, set=, plan=, times=, made=}, brought
--   up to date by IARebelPlan.update; IAImperialPlan.team(planner) -> its plan as IARebelPlan.team gives it, less the
--   clock's own intent.
-- Opponent reads (strategy S6, docs/strategy.md section 5): with an opponent model on the planner (planner.opponent,
--   IAReads.forPlanner on the public view only; IAMatch.new{reads=true}), the reads move the Imperial situation by
--   bounded factors, b = StrategyOpponent.bias(model, id), from 1 to 1 + bound (0.2 by default):
--   guards       a guard on a Rebel step the reads say the Rebels are going for is worth b times more, and raises the
--                hold by b times more (factor 1 + (protectFactor - 1) * b);
--   the runner   when no Rebel figure carries a token and none is on its way out, the read runner (who leads on what
--                the Rebels are going for) is the priority target, why 'read', worth b of what it leads on.
--   IAImperialPlan.runner(ctx, model) takes the model for that. IAImperialPlan.adapter(settings, planner) reads the
--   planner's model each time a situation is read. Without a model, everything is as above.
IAImperialPlan = IAImperialPlan or {}
local P = IAImperialPlan
local T, E, S = IATactics, IAEval, IASituation
local INF = math.huge

-- StrategyCore's weights for the Imperial plan. risk is lower than the Rebels' 0.25: an Imperial figure lost is
-- reinforced with threat and nothing the Empire needs is carried by one, so guarding where the heroes go is worth its
-- danger. stepTempo as the Rebels'. partial is 0, not the Rebels' 3: with it a hold that runs out just after the round
-- limit scored about three times a hold that runs out before it (measured on Aftermath, 18 November 2026).
P.CORE = {risk=0.1, stepTempo=2, partial=0}
P.DEFAULTS = {
  runner = 0.2,        -- the runner hunted (defeated or wounded), as a share of an ending
  runnerFactor = 1.5,  -- how much the runner hunted raises the hold on the clock (it slows the Rebels' chain)
}

local function copy(v)
  if type(v)~='table' then return v end
  local out = {}
  for k,x in pairs(v) do out[k] = copy(x) end
  return out
end
local function has(l, x) for _,v in ipairs(l or {}) do if v==x then return true end end return false end
local function addOnce(l, x) if not has(l, x) then l[#l+1] = x end end

function P.settings(t)
  t = t or {}
  for k in pairs(t) do if k~='core' and k~='situation' and k~='imperial' then return nil, 'unknown part '..tostring(k) end end
  local core = {}
  for k,v in pairs(P.CORE) do core[k] = v end
  for k,v in pairs(t.core or {}) do core[k] = v end
  local c, why = StrategyCore.settings(core)
  if not c then return nil, why end
  local s, why2 = S.settings(t.situation)
  if not s then return nil, why2 end
  local mine = {}
  for k,v in pairs(P.DEFAULTS) do mine[k] = v end
  for k,v in pairs(t.imperial or {}) do
    if P.DEFAULTS[k]==nil then return nil, 'unknown setting '..tostring(k) end
    if type(v)~='number' or v~=v or v<0 or v>1000 then return nil, k..' must be a number from 0 to 1000' end
    mine[k] = v
  end
  return {core=c, situation=s, imperial=mine}
end

-- The Rebels' runner ------------------------------------------------------------------------------------------------------
local function rebelFigure(f) return f and f.alive and f.side=='rebel' and not E.isObject(f) end
local function carries(f) for _ in pairs(f.carrying or {}) do return true end return false end

-- The read runner, if the model has one that is a Rebel figure still on the board.
local function readRunner(ctx, model)
  local r = model and model.reads
  local fid = r and r.runner
  local f = fid and ctx and ctx.rebel and ctx.rebel.s.figures[fid]
  if rebelFigure(f) then return fid end
  return nil
end

function P.runner(ctx, model)
  local r = ctx and ctx.rebel
  if not r then return nil end
  local s = r.s
  -- 1. a Rebel figure carrying a mission token: heroes before allies, then the order on the board
  for _,want in ipairs({true, false}) do
    for _,fid in ipairs(s.order or {}) do
      local f = s.figures[fid]
      if rebelFigure(f) and carries(f) and T.isHero(f)==want then return fid, 'carrying' end
    end
  end
  -- the steps the Rebels can work now: on each chain they know of, the first unfinished step whose needs are done
  local ready = {}
  local names = {}
  for name,ch in pairs(r.chains or {}) do if not name:find('#') and ch.goal and ch.reachable then names[#names+1] = name end end
  table.sort(names)
  for _,name in ipairs(names) do
    for _,id in ipairs(r.chains[name].steps or {}) do
      local o = r.obj[id]
      if o and o.progress<1 and o.kind~='all' and o.kind~='hold' then
        local ok = true
        for _,n in ipairs(o.needs or {}) do local x = r.obj[n] if x and x.progress<1 then ok = false end end
        if ok then addOnce(ready, id) break end
      end
    end
  end
  -- 2. nothing left to take on the way out: the figure nearest it
  for _,id in ipairs(ready) do
    local o = r.obj[id]
    if o.kind=='escape' and not o.takes then
      local best, who = INF, nil
      for _,p in ipairs(r.pieces) do
        for _,fid in ipairs(p.figures) do
          local d = S.spacesIn(r, o, s.figures[fid])
          if d and d<best then best, who = d, fid end
        end
      end
      if who then return who, 'escape' end
    end
  end
  -- (S6) the runner the board shows: who leads on what the Rebels are read as going for
  local read = readRunner(ctx, model)
  if read then return read, 'read' end
  -- 3. the fewest rounds to finish a step the Rebels can work now: travel and work, from the Rebel situation's rates
  local best, who = INF, nil
  for _,id in ipairs(ready) do
    local o = r.obj[id]
    for _,p in ipairs(r.pieces) do
      local rate, travel = S.rateIn(r, p, o, nil, 'plan-imperial')
      if rate and rate>0 then
        local rounds = (travel or 0)+(1-o.progress)/(rate*math.max(1, p.acts or 1))
        if rounds<best-1e-9 then best, who = rounds, p.figures[1] end
      end
    end
  end
  if who then return who, 'next step' end
  return nil
end

-- When the Rebels would finish ----------------------------------------------------------------------------------------
-- The rounds from now the Rebels' best plan needs, as the Empire reckons it: StrategyCore on the Rebels' situation the
-- Imperial situation keeps (ctx.rebel, read from the Imperial view), with the Rebels' own weights, its IAEval work in
-- the Imperial planner's memo. Endings that are only a hold (Breaking Point, Under Siege) don't count: there the clock is
-- the Rebels' threat. math.huge when no Rebel plan finishes within the horizon.
function P.rebelFinish(ctx)
  local r = ctx and ctx.rebel
  if not r then return INF end
  local adapter = {
    pieces = function() return r.pieces end,
    objectives = function() return r.objectives end,
    clock = function() return {now=r.now, deadline=r.deadline} end,
    rate = function(p, o, sit, from) return S.rateIn(r, p, o, from, 'plan-imperial') end,
    templates = function()
      local out = {}
      for _,t in ipairs(r.templates or {}) do
        local g = r.obj[t.goal]
        if g and g.kind~='hold' then out[#out+1] = t end
      end
      return out
    end,
  }
  local sit = StrategyCore.situation(adapter, {})
  local plan = StrategyCore.plans(adapter, sit, assert(IARebelPlan.settings()).core)[1]
  return plan and plan.expect and plan.expect.finish or INF, plan
end

-- The adapter -------------------------------------------------------------------------------------------------------------
local CLOCK = 'clock'

-- What the Imperial plan adds to the Imperial situation, once per situation read.
local function augment(ctx, set, model)
  if ctx.s5 then return end
  ctx.s5 = true
  local mine = set.imperial
  local hold = ctx.obj.hold
  if not (model and model.reads) then model = nil end
  -- (S6) a guard on what the Rebels are read as going for: worth more, and raising the hold more
  if model then
    for _,o in ipairs(ctx.objectives) do
      if o.kind=='protect' and o.of~=nil then
        local b = StrategyOpponent.bias(model, o.of)
        if b>1 then
          o.value = (o.value or 0)*b
          for _,en in ipairs(o.enables or {}) do en.factor = 1+((en.factor or 1)-1)*b end
          o.read = b
        end
      end
    end
  end
  -- the clock: a piece of its own that alone works the hold, running it out at the round limit
  ctx.pieces[#ctx.pieces+1] = {id=CLOCK, name='the clock', acts=1, figures={}, clock=true, roles={}, hero=false}
  if hold then hold.limit = hold.deadline end
  -- the race: the Empire's endings must come before the Rebels finish. The hold is as sure as the Rebels are slow (its
  -- deadline is when they would finish, so the margin is their finish less the round limit, and whatever slows them,
  -- through the enablers' factors, widens it); every other Imperial step must be done by then too.
  local finish = P.rebelFinish(ctx)
  ctx.rebelFinish = finish
  -- (at least this round: with the Rebels about to finish, this round is what the Empire has to stop them)
  local by = ctx.now+math.max(1, math.min(finish, set.core.horizon))-1
  for _,o in ipairs(ctx.objectives) do
    if o==hold then o.deadline = by
    elseif finish<INF and (not o.deadline or by<o.deadline) then o.deadline = by end
  end
  -- the Rebels' runner, hunted
  local fid, why = P.runner(ctx, model)
  local f = fid and ctx.s.figures[fid]
  if f and f.alive then
    local value = ctx.set.ending*mine.runner
    if why=='read' then value = value*StrategyOpponent.bias(model, model.reads.top) end
    local o = {id='hunt:runner', kind='hunt', target=fid, name='the runner, '..tostring(f.unit and f.unit.name or fid),
      figures={fid}, place=T.squaresOf(f), runner=fid, runnerWhy=why, needs={}, progress=0,
      value=value, deadline=finish<INF and by or ctx.deadline}
    ctx.obj[o.id] = o
    ctx.objectives[#ctx.objectives+1] = o
    S.gatedIn(ctx, o)
    if hold then o.enables = {{objective='hold', factor=mine.runnerFactor}} end
    ctx.runner, ctx.runnerWhy = fid, why
  end
  -- templates: the runner first, with the guards on the Rebels' next steps
  if ctx.obj['hunt:runner'] then
    local guards = {}
    for _,o in ipairs(ctx.objectives) do if o.kind=='protect' and o.progress<1 then guards[#guards+1] = o.id end end
    table.sort(guards)
    local goals = {}
    for _,t in ipairs(ctx.templates) do
      local g = ctx.obj[t.goal]
      if g and (g.kind=='hold' or g.kind=='wound-all') then addOnce(goals, t.goal) end
    end
    for _,g in ipairs(goals) do
      local with = {'hunt:runner'}
      for _,id in ipairs(guards) do with[#with+1] = id end
      ctx.templates[#ctx.templates+1] = {id='hunt:'..g, name='hunt the runner', goal=g, with=with}
    end
  end
end

function P.adapter(settings, planner)
  local set = settings or assert(P.settings())
  local base = S.adapter('imperial', set.situation)
  local a = {side='imperial'}
  for k,v in pairs(base) do a[k] = v end
  local function ctxOf(view)
    local ctx = base.read(view)
    augment(ctx, set, planner and planner.opponent)
    return ctx
  end
  a.read = ctxOf
  a.pieces = function(view) return ctxOf(view).pieces end
  a.objectives = function(view) return ctxOf(view).objectives end
  a.features = function(view) local ctx = ctxOf(view) ctx.features.runner = ctx.runner ctx.features.runnerWhy = ctx.runnerWhy return ctx.features end
  -- the plan looks as far as the later of the round limit and the hold's deadline (the Rebels' finish), so a hold the
  -- Rebels can't break before the limit counts as surer than one that just runs out
  a.clock = function(view)
    local ctx = ctxOf(view)
    local c = base.clock(view)
    local hold = ctx.obj.hold
    if c.deadline and hold and hold.deadline and hold.deadline>c.deadline then c.deadline = hold.deadline end
    return c
  end
  -- the clock alone works the hold, running it out by the round limit; the groups work everything else
  a.rate = function(piece, o, sit, from)
    if not piece or not o then return 0, 0, 0 end
    if piece.clock then
      if o.kind~='hold' then return 0, 0, 0 end
      local now = sit and sit.clock and sit.clock.now or 1
      local left = (o.limit or o.deadline or now)-now+1
      if left<=0 then return 0, 0, 0 end
      return (1-(o.progress or 0))/left, 0, 0
    end
    if o.kind=='hold' then return 0, 0, 0 end
    return base.rate(piece, o, sit, from)
  end
  a.cover = function(piece, task, sit)
    if not piece or piece.clock then return 0, 1000 end
    local target = task and sit and sit.piece and sit.piece[task.target]
    if target and target.clock then return 0, 1000 end
    return base.cover(piece, task, sit)
  end
  a.templates = function(sit)
    local ctx = base.read(sit and sit.view)
    augment(ctx, set, planner and planner.opponent)
    return ctx.templates
  end
  return a
end

function P.new(settings)
  local set = settings or assert(P.settings())
  local p = {side='imperial', set=set, plan=nil, times={}, made=0, team=P.team}
  p.adapter = P.adapter(set, p)
  return p
end

function P.team(p)
  local t = IARebelPlan.team(p)
  if not t then return nil end
  local keep = {}
  for _,i in ipairs(t.intents) do
    if i.piece~=CLOCK then
      -- a guard on the Rebels' way out stands on it: a figure on the exit square blocks the escape
      local o = p.obj and i.target~=nil and p.obj[i.target]
      if o and o.kind=='protect' and type(o.of)=='string' and o.of:find('^escape:') then i.block = true end
      keep[#keep+1] = i
    end
  end
  t.intents = keep
  -- the priority target: every group's attacks on it gain IASituation.focus's term, whatever its own task
  local h = p.obj and p.obj['hunt:runner']
  if h then t.focus, t.focusWhy = h.runner, h.runnerWhy end
  return t
end

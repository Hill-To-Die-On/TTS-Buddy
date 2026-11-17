-- Buddy's shared strategy core (docs/strategy.md, sections 1.1 to 1.3): plans over several turns for any game, built
-- from a game adapter. Pure Lua 5.2 with no Tabletop Simulator calls, no game's files and no random numbers: the same
-- situation always gives the same plan. Plans steer; the floor chooses. The core never returns a move, only an
-- intent per piece that the game's rules-based player adds to the scores it already computes.
--
-- The words. A situation is what one seat may know, read through the adapter from that seat's view. An objective is
-- something that wins or helps win. A task is what one piece does for the plan. A plan assigns a task to each piece
-- for one template (a plan shape). An intent is one piece's task as the floor reads it.
--
-- The adapter contract. Every call is optional; a missing one counts as empty, so a half-built adapter plans less,
-- never errors. Calls use a dot (adapter.pieces(view)), not a colon.
--   pieces(view)         -> list of pieces: {id=, name=, acts=} plus anything the adapter's own calls read. acts is
--                           the activations the piece gets each round (default 1). The role profile, if any, is the
--                           adapter's: the core only sees it through rate.
--   objectives(view)     -> list of objectives: {id=, name=, value=, progress=, needs=, enables=, deadline=,
--                           impossible=}. value is what finishing it is worth (0 for a step that scores nothing on
--                           its own); progress is 0 to 1 (1 is done); needs lists objective ids that must be done
--                           first; enables lists {objective=, add=, factor=}: once this objective is done inside a
--                           plan, the named objective's combined rate is multiplied by factor (default 1) and gains
--                           add progress a round (default 0; freed allies working a door). An enabler already done
--                           before the plan is the adapter's to reflect in its rates and pieces. deadline is the last
--                           round it may be finished in. impossible marks an objective nobody can finish now.
--   features(view)       -> map and environment, kept on the situation for the adapter's own rate calls.
--   clock(view)          -> {now=, deadline=} or {now=, left=}: the current round and the last one, or the rounds
--                           left counting this one. With neither, the settings' horizon.
--   rate(piece, objective, situation, from) -> rate, travel, risk (or one table {rate=, travel=, risk=}): progress
--                           a piece makes on the objective per activation once there; activations it needs to get
--                           there, from where it stands, or from objective id from when it moves on along the plan;
--                           and its expected loss per round while on that task, in score points.
--   templates            -> list of templates, or a function(situation) giving one: {id=, name=, goal=, with=,
--                           steps=, support=}. The steps are the goal and everything it needs, with the objectives in
--                           with (enablers) first, prerequisites before what needs them; steps= gives an explicit
--                           order instead. support lists non-objective tasks a piece may take, {task=, target=},
--                           such as {task='screen', target='tess'}.
--   cover(piece, task, situation) -> share, risk: for a support task, the share (0 to 1) of its target's risk the
--                           piece takes away, and the piece's own expected loss per round. (An addition to the
--                           design's list: it is how a screen lowers risk.)
--   steer(intent, option, score) -> the intent's term for one legal option, which StrategyCore.steer adds.
--   observe(fact)        -> takes a public fact for the opponent model (section 5); the core passes it on.
--   explain(plan, situation) -> a table of extra explanation parts merged over the core's (unknown= lists what the
--                           adapter isn't counting, for the words).
--
-- The calls.
--   StrategyCore.settings(t) -> the weights merged over DEFAULTS and checked; nil and why for an unknown name or a
--                           value out of range, as IAImperial.settings does.
--   StrategyCore.situation(adapter, view, fixed) -> the situation: pieces, objectives (lists, and by id), features,
--                           clock {now, left}, and fixed tasks {pieceId = {task=, target=}} a teammate has stated.
--   StrategyCore.plans(adapter, situation, settings) -> every template's best assignment as a plan, best first.
--   StrategyCore.decide(adapter, view, current, triggers, settings) -> {plan=, changed=, why=, reason=}: the plan to
--                           follow now. why is new, kept, better, broken or none. Call it at the start of each round
--                           and when a trigger fires (triggers are {kind=, breaks=, ...}; kind is progress, piece,
--                           arrival, deadline, intent or round). A better plan replaces the current one only when it
--                           scores switchMargin better; a broken plan (a step impossible or missing, an assigned piece
--                           gone, a stated intent it contradicts, a trigger with breaks=true) always re-plans.
--                           A trigger {kind='intent', piece=, task=, target=} fixes that piece's task (task=nil frees it).
--   StrategyCore.intents(plan, settings) -> {{piece=, task=, target=, weight=, because=}, ...} in piece order; none
--                           for no plan.
--   StrategyCore.steer(adapter, intents, piece, option, score) -> the floor's score plus the piece's intent term.
--   StrategyCore.observe(adapter, fact), StrategyCore.explain(plan) -> the plan's explanation parts (plan.why).
--
-- A plan: {id=, name=, goal=, steps={ids}, assign={pieceId={task=, target=}}, tasks={{piece=, task=, target=,
-- because=}} in piece order, order={pieceIds}, horizon=, expect={finish=, chance=, spare=, steps={id=finish}},
-- score=, risk=, fixed=, madeAt=, why=parts}. finish is in rounds from now (math.huge if not within the horizon).
-- because is a short code: bottleneck (the best rate on the slowest step), best (the best rate on its step), helps,
-- fixed (a teammate's stated task), support, reserve.
StrategyCore = StrategyCore or {}
local S = StrategyCore
local INF = math.huge
local DONE = 1e-7

S.DEFAULTS = {
  switchMargin = 0.1,  -- a better plan replaces the current one only when it scores this share more (of at least 1)
  chanceSlope = 1.5,   -- how sharply the chance to finish rises with each spare round (a logistic curve)
  chanceShift = 0.5,   -- rounds added to the margin first, so a plan that just fits is better than even
  tempo = 0.5,         -- each round to spare when the goal is done, times the chance of doing it
  stepTempo = 0,       -- the same for every other step worth something (0: only the goal's spare rounds count)
  partial = 0,         -- each share of a step worth something done by the clock but not finished, times its value
                       -- (0: only finished steps count; S4's IA plans use it so a door that can't fall still draws work)
  risk = 1,            -- each point of expected loss the adapter reports, per round a piece is exposed
  intent = 1,          -- the weight of a working piece's intent for the floor
  supportIntent = 0.5, -- the weight of a support task's intent
  horizon = 20,        -- rounds simulated at most: anything later doesn't finish
  passes = 20,         -- improvement passes at most over each assignment
}
local WHOLE = {horizon=true, passes=true}

function S.settings(t)
  local out = {}
  for k,v in pairs(S.DEFAULTS) do out[k] = v end
  for k,v in pairs(t or {}) do
    if S.DEFAULTS[k]==nil then return nil, 'unknown setting '..tostring(k) end
    if type(v)~='number' or v~=v or v<0 or v>1000 then return nil, k..' must be a number from 0 to 1000' end
    if WHOLE[k] and v~=math.floor(v) then return nil, k..' must be a whole number' end
    out[k] = v
  end
  if out.horizon<1 then return nil, 'horizon must be at least 1' end
  if out.chanceSlope<=0 then return nil, 'chanceSlope must be above 0' end
  return out
end

-- Small helpers ---------------------------------------------------------------------------------------------------------
local function list(v) if type(v)=='table' then return v end return {} end
local function num(v, d) if type(v)=='number' and v==v then return v end return d end
local function call(adapter, name, ...)
  local f = type(adapter)=='table' and adapter[name] or nil
  if type(f)=='function' then return f(...) end
  return nil
end
local function nameOf(t) return t and (t.name or tostring(t.id)) or nil end
local function progressOf(o) local p = num(o.progress, 0) if p<0 then return 0 end if p>1 then return 1 end return p end
local function actsOf(p) local a = num(p.acts, 1) if a<=0 then return 1e-6 end return a end
local function copyFixed(f)
  local out = {}
  for k,v in pairs(f or {}) do out[k] = {task=v.task, target=v.target} end
  return out
end

-- The situation -----------------------------------------------------------------------------------------------------------
function S.situation(adapter, view, fixed)
  local sit = {view=view, adapter=adapter, pieces={}, piece={}, objectives={}, objective={}, rates={}, covers={}}
  for _,p in ipairs(list(call(adapter, 'pieces', view))) do
    if type(p)=='table' and p.id~=nil and not sit.piece[p.id] then sit.pieces[#sit.pieces+1] = p; sit.piece[p.id] = p end
  end
  for _,o in ipairs(list(call(adapter, 'objectives', view))) do
    if type(o)=='table' and o.id~=nil and not sit.objective[o.id] then
      sit.objectives[#sit.objectives+1] = o; sit.objective[o.id] = o
    end
  end
  sit.features = call(adapter, 'features', view)
  local c = call(adapter, 'clock', view)
  if type(c)~='table' then c = {} end
  local now = num(c.now, 1)
  local left = num(c.left, nil)
  if left==nil and num(c.deadline, nil) then left = c.deadline-now+1 end
  sit.clock = {now=now, deadline=c.deadline, left=left}
  sit.fixed = {}
  for id,f in pairs(fixed or {}) do if sit.piece[id] and type(f)=='table' and f.task then sit.fixed[id] = {task=f.task, target=f.target} end end
  return sit
end

-- The adapter's rate, read once per piece, objective and starting point for each situation.
local function rateOf(sit, p, o, from)
  local k = tostring(p.id)..'\0'..tostring(o.id)..'\0'..tostring(from)
  local r = sit.rates[k]
  if not r then
    local a, b, c = call(sit.adapter, 'rate', p, o, sit, from)
    if type(a)=='table' then a, b, c = a.rate, a.travel, a.risk end
    r = {rate=math.max(0, num(a, 0)), travel=math.max(0, num(b, 0)), risk=math.max(0, num(c, 0))}
    sit.rates[k] = r
  end
  return r
end

local function coverOf(sit, p, support)
  local k = tostring(p.id)..'\0'..tostring(support.task)..'\0'..tostring(support.target)
  local r = sit.covers[k]
  if not r then
    local a, b = call(sit.adapter, 'cover', p, support, sit)
    local share = num(a, 0)
    if share<0 then share = 0 elseif share>1 then share = 1 end
    r = {share=share, risk=math.max(0, num(b, 0))}
    sit.covers[k] = r
  end
  return r
end

local function templatesOf(adapter, sit)
  local t = type(adapter)=='table' and adapter.templates or nil
  if type(t)=='function' then t = t(sit) end
  return list(t)
end

-- A template's steps, prerequisites first; nil when it names an objective the situation doesn't have.
local function prepare(sit, tpl)
  if type(tpl)~='table' or tpl.goal==nil then return nil end
  local order, seen, ok = {}, {}, true
  local function visit(id, depth)
    if not ok or seen[id] then return end
    local o = sit.objective[id]
    if not o or depth>64 then ok = false return end
    seen[id] = true
    for _,n in ipairs(list(o.needs)) do visit(n, depth+1) end
    order[#order+1] = id
  end
  for _,id in ipairs(list(tpl.steps)) do visit(id, 0) end
  for _,id in ipairs(list(tpl.with)) do visit(id, 0) end
  visit(tpl.goal, 0)
  if not ok then return nil end
  local goal = sit.objective[tpl.goal]
  if progressOf(goal)>=1 then return nil end
  local ev = {tpl=tpl, steps={}, index={}, supports={}}
  for _,id in ipairs(order) do
    local o = sit.objective[id]
    if progressOf(o)<1 then
      local st = {id=id, obj=o, remaining=1-progressOf(o), needs={}, boostedBy={}, impossible=o.impossible==true}
      ev.steps[#ev.steps+1] = st; ev.index[id] = #ev.steps
    end
  end
  for i,st in ipairs(ev.steps) do
    for _,n in ipairs(list(st.obj.needs)) do if ev.index[n] then st.needs[#st.needs+1] = ev.index[n] end end
  end
  for i,st in ipairs(ev.steps) do
    for _,e in ipairs(list(st.obj.enables)) do
      local j = type(e)=='table' and ev.index[e.objective] or nil
      if j then
        local b = ev.steps[j].boostedBy
        b[#b+1] = {from=i, add=math.max(0, num(e.add, 0)), factor=math.max(0, num(e.factor, 1))}
      end
    end
  end
  for _,sup in ipairs(list(tpl.support)) do
    if type(sup)=='table' and sup.task then ev.supports[#ev.supports+1] = sup end
  end
  ev.goal = ev.index[tpl.goal]
  -- Each piece's rate a round, rounds to get there and risk a round on each step, read once (the search's inner loop).
  ev.work, ev.go, ev.danger, ev.move, ev.share, ev.own, ev.shields = {}, {}, {}, {}, {}, {}, {}
  for pi,p in ipairs(sit.pieces) do
    local acts = actsOf(p)
    ev.work[pi], ev.go[pi], ev.danger[pi], ev.move[pi], ev.share[pi], ev.own[pi] = {}, {}, {}, {}, {}, {}
    for i,st in ipairs(ev.steps) do
      local r = rateOf(sit, p, st.obj, nil)
      ev.work[pi][i], ev.go[pi][i], ev.danger[pi][i] = r.rate*acts, r.travel/acts, r.risk
    end
    for k,sup in ipairs(ev.supports) do
      local c = coverOf(sit, p, sup)
      ev.share[pi][k], ev.own[pi][k] = c.share, c.risk
    end
  end
  for k,sup in ipairs(ev.supports) do
    for qi,q in ipairs(sit.pieces) do if q.id==sup.target then ev.shields[k] = qi end end
  end
  -- The bottleneck: the step that would take longest with the best piece on it (and any enabler's help).
  ev.difficulty, ev.bestRate = {}, {}
  local bottleneck, worst = nil, -1
  for i,st in ipairs(ev.steps) do
    local best = 0
    for pi,p in ipairs(sit.pieces) do
      if not sit.fixed[p.id] then local r = ev.work[pi][i] if r>best then best = r end end
    end
    local add = 0
    for _,b in ipairs(st.boostedBy) do add = add+b.add end
    ev.bestRate[i] = best
    local d = INF
    if best+add>0 then d = st.remaining/(best+add) end
    if st.impossible then d = INF end
    ev.difficulty[i] = d
    if best>0 and d>worst then bottleneck, worst = i, d end
  end
  ev.bottleneck = bottleneck
  return ev
end

-- Evaluation --------------------------------------------------------------------------------------------------------------
-- Slots: 1..#steps work on a step; #steps+k takes support task k; 0 is in reserve; -1 is a fixed task outside the plan.
local function leftOf(sit, set)
  local left = sit.clock.left
  if left==nil then return set.horizon end
  return left
end
local function leftFor(sit, set, o)
  local left = leftOf(sit, set)
  local d = num(o.deadline, nil)
  if d then left = math.min(left, d-sit.clock.now+1) end
  return left
end
local function chance(set, margin)
  if margin==-INF then return 0 end
  return 1/(1+math.exp(-set.chanceSlope*(margin+set.chanceShift)))
end

-- When each step finishes, in rounds from now (nil if not within the horizon): pieces work their step once they get
-- there and its needs are done; a step's rate is the sum of its pieces' rates, raised by enablers done in the plan;
-- when a step is done its pieces move on to the first unfinished step that can be worked (else the first unfinished).
-- With stop (rounds from now), it also gives each step's remaining work at that time (remAt).
local function simulate(sit, ev, assign, set, stop)
  local steps, pieces, work = ev.steps, sit.pieces, ev.work
  local n, np, horizon = #ev.steps, #sit.pieces, set.horizon
  local rem, doneAt, ready, rateNow, at, arrive = {}, {}, {}, {}, {}, {}
  local remAt = nil
  for i=1,n do rem[i] = steps[i].remaining; ready[i] = #steps[i].needs==0 end
  for pi=1,np do
    local s = assign[pi]
    if s and s>=1 and s<=n then at[pi], arrive[pi] = s, ev.go[pi][s] else at[pi], arrive[pi] = false, 0 end
  end
  local t, open = 0, n
  for _=1,8*(n+np)+16 do
    local dt = INF
    for i=1,n do
      local r = 0
      if ready[i] and not doneAt[i] and not steps[i].impossible then
        for pi=1,np do if at[pi]==i and arrive[pi]<=t+DONE then r = r+work[pi][i] end end
        local boosts = steps[i].boostedBy
        if #boosts>0 then
          local f, a = 1, 0
          for k=1,#boosts do local b = boosts[k] if doneAt[b.from] then f, a = f*b.factor, a+b.add end end
          r = r*f+a
        end
        if r>0 then local d = rem[i]/r if d<dt then dt = d end end
      end
      rateNow[i] = r
    end
    for pi=1,np do if at[pi] and arrive[pi]>t+DONE and arrive[pi]-t<dt then dt = arrive[pi]-t end end
    if stop and not remAt and (dt==INF or t+dt>=stop) and t<stop then
      remAt = {}
      for i=1,n do remAt[i] = math.max(0, rem[i]-rateNow[i]*(stop-t)) end
    end
    if dt==INF or t+dt>horizon then break end
    t = t+dt
    local finished = false
    for i=1,n do
      if not doneAt[i] and rateNow[i]>0 then
        rem[i] = rem[i]-rateNow[i]*dt
        if rem[i]<=DONE then doneAt[i], open, finished = t, open-1, true end
      end
    end
    if open==0 then break end
    if finished then
      local nx, first = nil, nil
      for i=1,n do
        if not doneAt[i] then
          if not ready[i] then
            local ok = true
            for _,j in ipairs(steps[i].needs) do if not doneAt[j] then ok = false end end
            ready[i] = ok
          end
          if ready[i] and not nx then nx = i end
          if not first then first = i end
        end
      end
      nx = nx or first
      -- A finished step's pieces move on to the first unfinished step that can be worked, else the first unfinished.
      for pi=1,np do
        local s = at[pi]
        if s and doneAt[s] then
          local key = s*(n+1)+nx
          local m = ev.move[pi][key]
          if m==nil then
            m = rateOf(sit, pieces[pi], steps[nx].obj, steps[s].id).travel/actsOf(pieces[pi])
            ev.move[pi][key] = m
          end
          at[pi] = nx
          if arrive[pi]<t then arrive[pi] = t end
          arrive[pi] = arrive[pi]+m
        end
      end
    end
  end
  if stop and not remAt then remAt = {} for i=1,n do remAt[i] = math.max(0, rem[i]) end end
  return doneAt, remAt
end

-- Score = value times chance to finish, for every step worth something, + tempo (rounds to spare on the goal, times
-- its chance) - risk (each exposed piece's expected loss a round, less what its screens take away, for the rounds
-- until the goal is done or the clock runs out). Kills have no term of their own: they count through the adapter's
-- rates and risks.
local function evaluate(sit, ev, assign, set)
  local doneAt, remAt = simulate(sit, ev, assign, set, set.partial>0 and leftOf(sit, set) or nil)
  local score, finishes = 0, {}
  for i,st in ipairs(ev.steps) do
    local f = doneAt[i] or INF
    finishes[i] = f
    local v = num(st.obj.value, 0)
    if v~=0 and f<INF then
      local l = leftFor(sit, set, st.obj)
      local c = chance(set, l-f)
      score = score+v*c
      if i~=ev.goal and set.stepTempo>0 and l>f then score = score+set.stepTempo*(l-f)*c end
    end
    if v~=0 and remAt and (f==INF or f>leftFor(sit, set, st.obj)) then
      score = score+set.partial*v*math.max(0, st.remaining-remAt[i])
    end
  end
  local goal = ev.steps[ev.goal]
  local finish = finishes[ev.goal]
  local left = leftFor(sit, set, goal.obj)
  local cg = 0
  if finish<INF then cg = chance(set, left-finish) end
  local spare = 0
  if finish<INF and left>finish then spare = left-finish end
  score = score+set.tempo*spare*cg
  local exposed = math.min(finish, leftOf(sit, set))
  if exposed<0 then exposed = 0 end
  local n = #ev.steps
  local shield = {}
  for pi=1,#sit.pieces do
    local s = assign[pi]
    if s and s>n then
      local ti = ev.shields[s-n]
      if ti then shield[ti] = math.min(1, (shield[ti] or 0)+ev.share[pi][s-n]) end
    end
  end
  local risk, worst, worstPiece = 0, 0, nil
  for pi,p in ipairs(sit.pieces) do
    local s, r = assign[pi], 0
    if s and s>=1 and s<=n then r = ev.danger[pi][s]*(1-(shield[pi] or 0))
    elseif s and s>n then r = ev.own[pi][s-n] end
    r = r*exposed
    risk = risk+r
    if r>worst then worst, worstPiece = r, pi end
  end
  score = score-set.risk*risk
  return {score=score, finish=finish, chance=cg, spare=spare, finishes=finishes, risk=risk, worst=worst, worstPiece=worstPiece}
end

-- Plan search -----------------------------------------------------------------------------------------------------------
local function slotFor(ev, fixed)
  local n = #ev.steps
  if fixed.task=='work' or fixed.task=='enable' then
    local i = ev.index[fixed.target]
    if i then return i end
  end
  if fixed.task=='reserve' then return 0 end
  for k,sup in ipairs(ev.supports) do if sup.task==fixed.task and sup.target==fixed.target then return n+k end end
  return -1
end

local function search(sit, ev, set)
  local pieces, n = sit.pieces, #ev.steps
  local assign, locked = {}, {}
  for pi,p in ipairs(pieces) do
    local f = sit.fixed[p.id]
    if f then assign[pi], locked[pi] = slotFor(ev, f), true end
  end
  -- The bottleneck first: steps by how long they would take with the best piece on them, slowest first, each taking
  -- the free piece with the best rate on it.
  local order = {}
  for i=1,n do if ev.bestRate[i]>0 and not ev.steps[i].impossible then order[#order+1] = i end end
  table.sort(order, function(a, b)
    if ev.difficulty[a]~=ev.difficulty[b] then return ev.difficulty[a]>ev.difficulty[b] end
    return a<b
  end)
  for _,i in ipairs(order) do
    local best, bestRate = nil, 0
    for pi,p in ipairs(pieces) do
      if assign[pi]==nil then
        local r = ev.work[pi][i]
        if r>bestRate then best, bestRate = pi, r end
      end
    end
    if best then assign[best] = i end
  end
  local slots = {}
  for i=1,n do slots[#slots+1] = i end
  for k=1,#ev.supports do slots[#slots+1] = n+k end
  slots[#slots+1] = 0
  -- Every other piece where it adds most.
  for pi=1,#pieces do
    if assign[pi]==nil then
      local bestSlot, bestScore = 0, -INF
      for _,slot in ipairs(slots) do
        assign[pi] = slot
        local sc = evaluate(sit, ev, assign, set).score
        if sc>bestScore+1e-9 then bestSlot, bestScore = slot, sc end
      end
      assign[pi] = bestSlot
    end
  end
  -- Then single moves and swaps while the score improves, taking the best change each pass.
  local current = evaluate(sit, ev, assign, set).score
  for _=1,set.passes do
    local gain, move = 1e-9*math.max(1, math.abs(current)), nil
    for pi=1,#pieces do
      if not locked[pi] then
        local was = assign[pi]
        for _,slot in ipairs(slots) do
          if slot~=was then
            assign[pi] = slot
            local sc = evaluate(sit, ev, assign, set).score
            if sc-current>gain then gain, move = sc-current, {pi, slot} end
          end
        end
        assign[pi] = was
      end
    end
    for pi=1,#pieces do
      for pj=pi+1,#pieces do
        if not locked[pi] and not locked[pj] and assign[pi]~=assign[pj] then
          assign[pi], assign[pj] = assign[pj], assign[pi]
          local sc = evaluate(sit, ev, assign, set).score
          if sc-current>gain then gain, move = sc-current, {pi, assign[pi], pj, assign[pj]} end
          assign[pi], assign[pj] = assign[pj], assign[pi]
        end
      end
    end
    if not move then break end
    assign[move[1]] = move[2]
    if move[3] then assign[move[3]] = move[4] end
    current = current+gain
  end
  return assign
end

-- The plan, its intents' reasons and its explanation parts -----------------------------------------------------------
local function build(sit, ev, assign, set)
  local e = evaluate(sit, ev, assign, set)
  local n, tpl = #ev.steps, ev.tpl
  local plan = {id=tpl.id, name=tpl.name, goal=tpl.goal, steps={}, assign={}, tasks={}, order={},
    horizon=leftOf(sit, set), score=e.score, risk=e.risk, fixed=copyFixed(sit.fixed)}
  plan.expect = {finish=e.finish, chance=e.chance, spare=e.spare, steps={}}
  for i,st in ipairs(ev.steps) do plan.steps[i] = st.id; plan.expect.steps[st.id] = e.finishes[i] end
  local bestOn = {}
  for pi,p in ipairs(sit.pieces) do
    local s = assign[pi]
    if s and s>=1 and s<=n then
      local r = ev.work[pi][s]
      if bestOn[s]==nil or r>bestOn[s] then bestOn[s] = r end
    end
  end
  local ranks = {}
  for pi,p in ipairs(sit.pieces) do
    local s, task, target, because = assign[pi] or 0, 'reserve', nil, 'reserve'
    local fixed = sit.fixed[p.id]
    if s>=1 and s<=n then
      local st = ev.steps[s]
      task, target = 'work', st.id
      if #list(st.obj.enables)>0 then task = 'enable' end
      local r = ev.work[pi][s]
      if r>0 and r>=bestOn[s] then
        because = 'best'
        if s==ev.bottleneck and r>=ev.bestRate[s] then because = 'bottleneck' end
      else
        because = 'helps'
      end
      ranks[pi] = s
    elseif s>n then
      local sup = ev.supports[s-n]
      task, target, because = sup.task, sup.target, 'support'
      ranks[pi] = n+1
    elseif s==-1 and fixed then
      task, target = fixed.task, fixed.target
      ranks[pi] = n+2
    else
      ranks[pi] = n+3
    end
    if fixed then because = 'fixed' end
    plan.assign[p.id] = {task=task, target=target}
    plan.tasks[#plan.tasks+1] = {piece=p.id, task=task, target=target, because=because}
  end
  -- Who acts first, where the side may choose: the earliest step's pieces, then support, then the rest.
  local idx = {}
  for pi=1,#sit.pieces do idx[pi] = pi end
  table.sort(idx, function(a, b) if ranks[a]~=ranks[b] then return ranks[a]<ranks[b] end return a<b end)
  for k,pi in ipairs(idx) do plan.order[k] = sit.pieces[pi].id end
  -- Explanation parts: goal, step, who does what and why, the clock, the main risk.
  local goal = ev.steps[ev.goal].obj
  local parts = {goal={id=goal.id, name=nameOf(goal), value=num(goal.value, 0)}, steps={}, who={}}
  for i,st in ipairs(ev.steps) do
    local enables = {}
    for _,en in ipairs(list(st.obj.enables)) do
      local o = sit.objective[en.objective]
      if o and ev.index[en.objective] then enables[#enables+1] = nameOf(o) end
    end
    parts.steps[i] = {id=st.id, name=nameOf(st.obj), task=(#list(st.obj.enables)>0) and 'enable' or 'work',
      finish=e.finishes[i], enables=enables}
  end
  parts.step = parts.steps[1]
  for k,t in ipairs(plan.tasks) do
    local p = sit.piece[t.piece]
    local targetName = nil
    if t.target~=nil then
      targetName = nameOf(sit.objective[t.target]) or nameOf(sit.piece[t.target]) or tostring(t.target)
    end
    parts.who[k] = {piece=t.piece, name=nameOf(p), task=t.task, target=t.target, targetName=targetName, because=t.because}
  end
  parts.clock = {left=leftFor(sit, set, goal), need=e.finish, spare=e.spare, chance=e.chance}
  if e.worstPiece then
    local p = sit.pieces[e.worstPiece]
    parts.risk = {piece=p.id, name=nameOf(p), amount=e.worst}
  end
  local extra = call(sit.adapter, 'explain', plan, sit)
  if type(extra)=='table' then for k,v in pairs(extra) do if parts[k]==nil then parts[k] = v end end end
  plan.why = parts
  return plan
end

function S.plans(adapter, sit, settings)
  local set = settings or S.DEFAULTS
  local out = {}
  if type(sit)~='table' or #sit.pieces==0 then return out end
  for k,tpl in ipairs(templatesOf(adapter, sit)) do
    local ev = prepare(sit, tpl)
    if ev and #ev.steps>0 then
      local plan = build(sit, ev, search(sit, ev, set), set)
      plan.rank = k
      out[#out+1] = plan
    end
  end
  table.sort(out, function(a, b) if a.score~=b.score then return a.score>b.score end return a.rank<b.rank end)
  for _,p in ipairs(out) do p.rank = nil end
  return out
end

-- Re-planning ---------------------------------------------------------------------------------------------------------
local function templateById(adapter, sit, id)
  for _,tpl in ipairs(templatesOf(adapter, sit)) do if type(tpl)=='table' and tpl.id==id then return tpl end end
  return nil
end

-- Why the current plan can't go on, or nil.
local function broken(adapter, sit, plan)
  for id in pairs(plan.assign or {}) do if not sit.piece[id] then return 'piece' end end
  for id,t in pairs(plan.assign or {}) do
    local f = sit.fixed[id]
    if f and (f.task~=t.task or f.target~=t.target) then return 'intent' end
  end
  for id in pairs(sit.fixed) do if not (plan.assign or {})[id] then return 'intent' end end
  if not templateById(adapter, sit, plan.id) then return 'template' end
  for _,id in ipairs(plan.steps or {}) do
    local o = sit.objective[id]
    if not o or (o.impossible==true and progressOf(o)<1) then return 'step' end
  end
  local goal = sit.objective[plan.goal]
  if not goal then return 'step' end
  if progressOf(goal)>=1 then return 'done' end
  return nil
end

-- The current plan's assignment scored on the new situation.
local function rescore(adapter, sit, plan, set)
  local ev = prepare(sit, templateById(adapter, sit, plan.id))
  if not ev or #ev.steps==0 then return nil end
  local n, assign = #ev.steps, {}
  for pi,p in ipairs(sit.pieces) do
    local t = plan.assign[p.id]
    local slot = 0
    if sit.fixed[p.id] then slot = slotFor(ev, sit.fixed[p.id])
    elseif t and (t.task=='work' or t.task=='enable') then
      slot = ev.index[t.target] or 0
      if slot==0 then
        slot = 1 -- its step is done: it moves on to the first unfinished one
      end
    elseif t and t.task~='reserve' then
      for k,sup in ipairs(ev.supports) do if sup.task==t.task and sup.target==t.target then slot = n+k end end
    end
    assign[pi] = slot
  end
  return build(sit, ev, assign, set)
end

local function same(a, b)
  if a.id~=b.id then return false end
  for id,t in pairs(a.assign) do
    local u = b.assign[id]
    if not u or u.task~=t.task or u.target~=t.target then return false end
  end
  for id in pairs(b.assign) do if not a.assign[id] then return false end end
  return true
end

function S.decide(adapter, view, current, triggers, settings)
  local set = settings or S.DEFAULTS
  local fixed = copyFixed(type(current)=='table' and current.fixed or nil)
  local breaks = false
  for _,t in ipairs(list(triggers)) do
    if type(t)=='table' then
      if t.kind=='intent' and t.piece~=nil then
        if t.task then fixed[t.piece] = {task=t.task, target=t.target} else fixed[t.piece] = nil end
      end
      if t.breaks then breaks = true end
    end
  end
  local sit = S.situation(adapter, view, fixed)
  local best = S.plans(adapter, sit, set)[1]
  if not best then return {plan=nil, changed=current~=nil, why='none'} end
  if type(current)~='table' then
    best.madeAt = 1
    return {plan=best, changed=true, why='new'}
  end
  local revision = num(current.madeAt, 0)
  local reason = broken(adapter, sit, current)
  if not reason and breaks then reason = 'trigger' end
  if reason then
    local changed = not same(best, current)
    best.madeAt = changed and revision+1 or revision
    return {plan=best, changed=changed, why='broken', reason=reason}
  end
  local kept = rescore(adapter, sit, current, set)
  if not kept then
    best.madeAt = revision+1
    return {plan=best, changed=true, why='broken', reason='template'}
  end
  if not same(best, kept) and best.score>kept.score+set.switchMargin*math.max(math.abs(kept.score), 1) then
    best.madeAt = revision+1
    return {plan=best, changed=true, why='better'}
  end
  kept.madeAt = revision
  return {plan=kept, changed=false, why='kept'}
end

-- For the floor -------------------------------------------------------------------------------------------------------
local SUPPORT = {screen=true, escort=true, support=true, hold=true, hunt=true, recover=true}
function S.intents(plan, settings)
  local set = settings or S.DEFAULTS
  local out = {}
  if type(plan)~='table' then return out end
  for _,t in ipairs(list(plan.tasks)) do
    local w = set.intent
    if t.task=='reserve' then w = 0 elseif SUPPORT[t.task] then w = set.supportIntent end
    out[#out+1] = {piece=t.piece, task=t.task, target=t.target, weight=w, because=t.because}
  end
  return out
end

function S.steer(adapter, intents, piece, option, score)
  for _,i in ipairs(list(intents)) do
    if i.piece==piece then return score+num(call(adapter, 'steer', i, option, score), 0) end
  end
  return score
end

function S.observe(adapter, fact) call(adapter, 'observe', fact) end

function S.explain(plan) if type(plan)~='table' then return nil end return plan.why end

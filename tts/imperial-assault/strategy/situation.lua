-- Imperial Assault situation and objective graphs (phase S3 of docs/strategy.md, sections 1.2 and 4): the reading half
-- of the IA adapter for the shared strategy core (tts/strategy/core.lua). Pure Lua 5.2 with no Tabletop Simulator calls
-- and no random numbers. Needs the tactics, IAEval, IAView, StrategyCore and IARoles loaded first (strategy/files.json).
--
-- IASituation.adapter(side, settings) -> an adapter for StrategyCore, for one side, reading only that side's view:
--   'rebel'     the view is IAView.rebel(state, tracker, opts): a copy holding only what the Rebels may know.
--   'imperial'  the view is IASituation.imperialView(match): the Imperial view (IAView.of, with hidden) and a copy of
--               the board, the mission's endings (the hidden ones marked) and its rules. The Imperial player is the
--               games master, so it knows the mission; it never sees the Rebels' secret or plan.
--   The adapter's calls are the core's contract (core.lua header):
--   pieces(view)       the side's groups (a hero is a group of one; allies and Imperial groups as on the table), each
--                      {id, name, acts, figures, hero, profile, roles} with the IARoles profile of its first figure.
--   objectives(view)   the objective graph. Each objective: {id, name, kind, value, progress, needs, enables, deadline,
--                      impossible, why, place, target, ...}. Kinds: interact (a test or an action on a token, door or
--                      figure), open (a door opened with an action), destroy (an object or door attacked), take (a
--                      token picked up), escape (out by a way out), stand (be at a place), hunt (Imperial figures
--                      defeated), hold (the clock run out), wound-all (every hero wounded), protect (an Imperial guard
--                      on what the Rebels need), all (a count of other objectives). Ids are kind:target ('open:cell-door').
--   features(view)     doors (how this side gets each one open), tokens, objects, points, regions, the chains for each
--                      ending ({goal, steps, with, reachable, why, assumed}) and, on the Imperial side only, gm: what the
--                      Imperial view already holds for the games master (reserved groups, unrevealed events, the hand).
--   clock(view)        {now=round, deadline=the earliest round limit of either side's endings}.
--   rate(piece, objective, situation, from) -> rate, travel, risk: IAEval's expected damage over the target's health
--                      for attacks, the exact chance of passing a test (every face of the attribute dice) for tests, one
--                      for an action; travel is the walking spaces (every door counted open: doors are steps of their
--                      own) less the reach the work needs, over two moves an activation; risk is the expected damage
--                      the opposing figures that can reach that place deal the piece in a round, over its health left,
--                      times the wound setting.
--   cover(piece, task, situation) -> share, risk for a screen (the share of the target's risk taken by role).
--   templates(situation) -> per ending: rush (the chain alone) and enable (with the enablers first); the Empire's hold,
--                      screen (hold with guards on what the Rebels need) and focus (wound every hero); jobs from the
--                      mission's rules when a side knows no ending it can work on.
--   steer(intent, option, score) -> IASituation.steer(intent, option): the floor's intent term (S4, see below).
--   observe(fact)      keeps a public fact (kind, by, target, round, amount...) for the opponent model (S6); a fact
--                      with a hidden, reserved, events or hand field is refused. adapter.facts() lists them.
--   explain(plan, situation) -> {unknown=} what the plan isn't counting (unmodelled abilities, guessed links).
-- IASituation.imperialView(match) -> the Imperial planner's view, built from IAView.of(match, 'imperial') and copies.
-- IASituation.DEFAULTS, IASituation.settings(t): the named weights, merged and checked as StrategyCore.settings does.
-- IASituation.steer(intent, option, settings) -> the floor's term for one option under a seat's copy of an intent (S4;
--   pure, so a Rebel seat scores its options from rv.team alone). S5 adds two option fields only the Imperial floor
--   sets (hold: ending on a stand or blocking intent's very square; chase: closing on the figure a hunt names), so the
--   Rebel floor's terms are as S4 measured them.
-- IASituation.focus(plan, option, settings) -> the term for an attack on a plan copy's focus (S5: the Empire's priority
--   target, the Rebels' runner), whatever the attacker's own task.
-- IASituation.rateIn, spacesIn, gatedIn: the adapter's rate, walking spaces and door gating on a situation read here,
--   for imperial-plan.lua, which adds objectives of its own (S5). On the Imperial side the read situation keeps the
--   Rebels' situation as the Empire sees it (ctx.rebel, from the Imperial view only), with its templates and clock.
-- Each side's IAEval work is done in a memo of its own ('plan-rebel', 'plan-imperial'); the caller's is put back.
-- IASituation.adapter(side, settings, {memo=name}) names another memo: the opponent model (strategy S6, reads.lua)
-- reads the other side's graph in its reader's own memo ('reads-rebel', 'reads-imperial'), never that side's planner's.
IASituation = IASituation or {}
local S = IASituation
local T, E, V = IATactics, IAEval, IAView
local key = T.key
local INF = math.huge

S.DEFAULTS = {
  ending = 100,         -- an ending won
  step = 0.1,           -- each other step on an ending's chain, as a share of the ending: progress worth having
  protect = 0.1,        -- an Imperial guard on what the Rebels need, as a share of an ending
  protectFactor = 1.25, -- how much a guarded objective raises the Empire's rate on holding the clock
  wound = 10,           -- a piece's whole health lost, in score points, for risk
  rangedReach = 4,      -- spaces a ranged figure works from, for travel
  threatReach = 5,      -- spaces beyond its speed an opposing ranged figure threatens
  jobs = 8,             -- most targets one counted ending lists
  -- The floor's intent terms (S4, IASituation.steer), in the floor's own points, times the intent's weight:
  steerMove = 3,        -- each space nearer a working intent's place (less the reach the work needs)
  steerWork = 30,       -- the interaction that works the intent's objective (a terminal, a door, a token)
  steerAttack = 20,     -- each point of damage expected on the intent's target (an object, or a figure it hunts)
  steerScreen = 2,      -- each space a screen stands beyond 2 from the piece it screens
  steerGuard = 4,       -- attacking a figure that threatens the piece it screens
  -- (S5) two more, used only when the option says so, so the Rebel floor's terms are as S4 measured them:
  steerHold = 12,       -- ending on the very square a stand intent names (option.hold: Under Siege's capture sites)
  steerChase = 1,       -- each space nearer the figure a hunt names (option.chase: the Empire after the runner)
  steerFocus = 8,       -- each point of damage expected on the plan's focus (S.focus: the Empire's priority target)
}
function S.settings(t)
  local out = {}
  for k,v in pairs(S.DEFAULTS) do out[k] = v end
  for k,v in pairs(t or {}) do
    if S.DEFAULTS[k]==nil then return nil, 'unknown setting '..tostring(k) end
    if type(v)~='number' or v~=v or v<0 or v>1000 then return nil, k..' must be a number from 0 to 1000' end
    out[k] = v
  end
  return out
end

-- Small helpers ---------------------------------------------------------------------------------------------------------
local function list(v) if type(v)=='table' then return v end if v==nil then return {} end return {v} end
local function has(l, x) for _,v in ipairs(l or {}) do if v==x then return true end end return false end
local function addOnce(l, x) if not has(l, x) then l[#l+1] = x end end
local function xy(k) local x, y = k:match('^(%-?%d+),(%-?%d+)$') return tonumber(x), tonumber(y) end
local function other(side) if side=='rebel' then return 'imperial' end return 'rebel' end
local deep = V.deepCopy

-- IAEval's memo for each side's planner ---------------------------------------------------------------------------------
local NAMES = {'imperial', 'rebel', 'other', 'roles', 'plan-rebel', 'plan-imperial', 'reads-rebel', 'reads-imperial'}
local function currentMemo()
  local was, markers = {}, {}
  for i,who in ipairs(NAMES) do
    was[i] = E.memoOf(who)
    markers[i] = {outcomes={}, dealt={}, dealtCount=0, means={}}
    E.swapMemo(who, markers[i])
  end
  local ok = pcall(E.outcomes, {'red'}, true)
  local found = nil
  for i,who in ipairs(NAMES) do
    E.swapMemo(who, was[i])
    if ok and found==nil and markers[i].outcomes['a:red']~=nil then found = who end
  end
  return found
end
local function privately(name, fn, ...)
  local previous = currentMemo()
  E.use(name)
  local r = {pcall(fn, ...)}
  E.use(previous or 'other')
  if not r[1] then error(r[2], 0) end
  return table.unpack(r, 2, 4)
end

-- Walking -----------------------------------------------------------------------------------------------------------------
-- Spaces from a set of squares by legal steps, never into blocking or impassable terrain (difficult terrain counts 1).
local function spread(prep, map, starts)
  local dist, queue, head = {}, {}, 1
  for _,sq in ipairs(starts) do
    local k = key(sq[1], sq[2])
    if map.squares[k] and dist[k]==nil then dist[k] = 0; queue[#queue+1] = {sq[1], sq[2]} end
  end
  while head<=#queue do
    local sq = queue[head]; head = head+1
    local k = key(sq[1], sq[2])
    local row = prep[k]
    if row then
      for i,dir in ipairs(T.DIRECTIONS) do
        local nx, ny = sq[1]+dir[1], sq[2]+dir[2]
        local nk = key(nx, ny)
        if row[i] and dist[nk]==nil then
          local q = map.squares[nk]
          if q and q.terrain~='blocking' and q.terrain~='impassable' then dist[nk] = dist[k]+1; queue[#queue+1] = {nx, ny} end
        end
      end
    end
  end
  return dist
end

-- Regions: squares joined with the doors as they stand, and the closed doors between them.
local function regions(ctx)
  local s = ctx.s
  local prep = T.prepared(s).move
  local of, n = {}, 0
  local ks = {}
  for k in pairs(s.map.squares) do ks[#ks+1] = k end
  table.sort(ks)
  for _,k in ipairs(ks) do
    local q = s.map.squares[k]
    if of[k]==nil and q.terrain~='blocking' and q.terrain~='impassable' then
      n = n+1
      local x, y = xy(k)
      for kk in pairs(spread(prep, s.map, {{x, y}})) do of[kk] = n end
    end
  end
  ctx.regionOf, ctx.regionCount = of, n
  -- Closed doors join the regions on their two sides.
  ctx.doorLinks = {}
  local ids = {}
  for id in pairs(s.map.doors) do ids[#ids+1] = id end
  table.sort(ids)
  ctx.doorIds = ids
  for _,id in ipairs(ids) do
    if s.doors[id] and not s.doors[id].open then
      local rs = {}
      for k in pairs(s.map.doors[id].squares) do local r = of[k] if r then addOnce(rs, r) end end
      ctx.doorLinks[id] = rs
    end
  end
end

-- The regions a set of squares is in, or next to (a token on blocking terrain is worked from beside it).
local function regionsOf(ctx, squares)
  local out = {}
  for _,sq in ipairs(squares) do
    local r = ctx.regionOf[key(sq[1], sq[2])]
    if r then addOnce(out, r)
    else
      for _,d in ipairs(T.DIRECTIONS) do
        local rr = ctx.regionOf[key(sq[1]+d[1], sq[2]+d[2])]
        if rr then addOnce(out, rr) end
      end
    end
  end
  return out
end

-- Which regions this side's pieces can walk to now, and the doors to the rest (fewest doors first).
local function reach(ctx)
  local start = {}
  for _,p in ipairs(ctx.pieces) do
    for _,fid in ipairs(p.figures) do
      local f = ctx.s.figures[fid]
      for _,r in ipairs(regionsOf(ctx, T.squaresOf(f))) do addOnce(start, r) end
    end
  end
  local via, seen, queue, head = {}, {}, {}, 1
  for _,r in ipairs(start) do seen[r] = true; queue[#queue+1] = r end
  while head<=#queue do
    local r = queue[head]; head = head+1
    for _,id in ipairs(ctx.doorIds) do
      local rs = ctx.doorLinks[id]
      if rs and has(rs, r) then
        for _,r2 in ipairs(rs) do
          if not seen[r2] then seen[r2] = true; via[r2] = {door=id, from=r}; queue[#queue+1] = r2 end
        end
      end
    end
  end
  ctx.reached, ctx.via = seen, via
  ctx.startRegions = start
end

-- The door to pass last on the way to these squares, or nil when they can be walked to now (or never). A way through
-- door except (the door the thing at these squares opens) is taken only when there is no other: a terminal beside the
-- door it opens is worked from the near side (A Simple Task's hangar terminal), never behind its own door.
local function gateOf(ctx, squares, except)
  local rs = regionsOf(ctx, squares)
  local best, fallback = nil, nil
  for _,r in ipairs(rs) do if has(ctx.startRegions, r) then return nil end end
  for _,r in ipairs(rs) do
    if ctx.reached[r] then
      local n, rr, uses = 0, r, false
      while ctx.via[rr] do
        if except and ctx.via[rr].door==except then uses = true end
        n = n+1; rr = ctx.via[rr].from
      end
      local cand = {n=n, door=ctx.via[r].door}
      if uses then
        if not fallback or n<fallback.n then fallback = cand end
      elseif not best or n<best.n then best = cand end
    end
  end
  if not best and fallback then
    if fallback.door==except then return nil, false end
    best = fallback
  end
  return best and best.door or nil, #rs>0 and best==nil
end

-- Distances to an objective's place, with every door open (cached per objective).
local function distTo(ctx, o)
  local d = ctx.dist[o.id]
  if not d then
    d = spread(T.prepared(ctx.open).move, ctx.s.map, o.place or {})
    ctx.dist[o.id] = d
  end
  return d
end
local function spacesTo(ctx, o, f)
  local d = distTo(ctx, o)
  local best = nil
  for _,sq in ipairs(T.squaresOf(f)) do
    local v = d[key(sq[1], sq[2])]
    if v and (not best or v<best) then best = v end
  end
  return best
end

-- Where things are ---------------------------------------------------------------------------------------------------------
local function squaresOfThing(ctx, id)
  local s = ctx.s
  local out = {}
  if s.tokens and s.tokens[id] and s.tokens[id].active~=false then out[1] = {s.tokens[id].x, s.tokens[id].y} return out end
  local o = s.objects and s.objects[id]
  if o and o.alive then for _,sq in ipairs(o.squares or {{o.x, o.y}}) do out[#out+1] = {sq[1], sq[2]} end return out end
  local door = s.map.doors[id]
  if door then for k in pairs(door.squares) do local x, y = xy(k); out[#out+1] = {x, y} end
    table.sort(out, function(a, b) if a[1]~=b[1] then return a[1]<b[1] end return a[2]<b[2] end)
    return out
  end
  local f = s.figures[id]
  if f and f.alive then for _,sq in ipairs(T.squaresOf(f)) do out[#out+1] = sq end return out end
  for _,q in ipairs(s.map.points or {}) do
    if q.id==id or (id=='entrance' and q.kind=='entrance') then out[#out+1] = {q.x, q.y} end
  end
  return out
end

-- Tokens, objects, figures or doors a rule's target names (an id, a kind, a colour, or a list of those).
local function targetsOf(ctx, target)
  local s = ctx.s
  local out = {}
  for _,t in ipairs(list(target)) do
    if type(t)=='string' then
      local found = false
      if (s.tokens or {})[t] or (s.objects or {})[t] or s.map.doors[t] or s.figures[t] then addOnce(out, t); found = true end
      if not found then
        local ids = {}
        for tid,tk in pairs(s.tokens or {}) do if tk.active~=false and (tk.kind==t or tk.colour==t) then ids[#ids+1] = tid end end
        for _,oid in ipairs(s.objectOrder or {}) do local o = s.objects[oid] if o.alive and o.kind==t then ids[#ids+1] = oid end end
        if t=='door' then for _,id in ipairs(ctx.doorIds) do if not s.doors[id].open then ids[#ids+1] = id end end end
        for _,fid in ipairs(s.order or {}) do
          local f = s.figures[fid]
          if f.alive and (f.group==t or (f.unit and f.unit.id==t)) then ids[#ids+1] = fid end
        end
        table.sort(ids)
        for _,id in ipairs(ids) do addOnce(out, id) end
      end
    end
  end
  return out
end

-- Who may do a rule's work (its by field), as rebel.lua reads it.
local function fits(by, f, side)
  local function ok(b)
    if b==nil or b=='any' then return true end
    if b=='rebel' or b=='imperial' then return f.side==b end
    if b=='hero' or b=='heroes' then return T.isHero(f) end
    if b=='healthy hero' then return T.isHero(f) and not f.wounded end
    return f.id==b or f.group==b or (f.unit and f.unit.id==b)
  end
  if type(by)=='table' then for _,b in ipairs(by) do if ok(b) then return true end end return false end
  return ok(by)
end
local function forSide(by, side)
  if by==nil or by=='any' then return true end
  if type(by)=='table' then for _,b in ipairs(by) do if forSide(b, side) then return true end end return false end
  if by=='imperial' then return side=='imperial' end
  if by=='rebel' or by=='hero' or by=='heroes' or by=='healthy hero' then return side=='rebel' end
  return true -- a named figure: whichever side it is on decides, in fits
end

-- Tests: the exact chance of at least need successes (surges) from the dice, every face counted.
local function surgeAtLeast(pool, need)
  if need<=0 then return 1 end
  local dist = {[0]=1}
  for _,c in ipairs(pool) do
    local faces = T.DICE[c] and T.DICE[c].faces or {}
    local nd = {}
    for n,p in pairs(dist) do
      for _,face in ipairs(faces) do
        local m = n+(face.surge or 0)
        nd[m] = (nd[m] or 0)+p/#faces
      end
    end
    dist = nd
  end
  local out = 0
  for n,p in pairs(dist) do if n>=need then out = out+p end end
  return out
end
local function testChance(ctx, f, test, subject)
  if not test then return 1 end
  local specs = {}
  if test.byColour then
    local tk = ctx.s.tokens and ctx.s.tokens[subject]
    local colour = tk and tk.colour
    if colour and test.byColour[colour] then specs[1] = test.byColour[colour]
    else for _,c in ipairs({'red', 'blue', 'green', 'yellow'}) do if test.byColour[c] then specs[#specs+1] = test.byColour[c] end end end
  else specs[1] = test end
  local need0 = 0
  if ctx.s.testTokens and subject then need0 = ctx.s.testTokens[subject] or 0 end
  local total = 0
  for _,spec in ipairs(specs) do
    local need = (spec.successes or 1)-need0
    local best = 0
    if T.isHero(f) then
      local attrs = T.stat(f, 'attributes') or f.unit.attributes or {}
      for _,a in ipairs(spec.attributes or {}) do
        local p = surgeAtLeast(list(attrs[a]), need)
        if p>best then best = p end
      end
    elseif f.unit.elite then best = need<=1 and 1 or 0 end
    total = total+best
  end
  if #specs==0 then return 0 end
  return total/#specs
end

-- The view, read --------------------------------------------------------------------------------------------------------
local function ruleOn(view, r)
  local on = (view.ruleOn or {})[r.id]
  if on==nil then on = r.active~=false end
  return on==true
end
local function activeRules(view, side, kind)
  local out = {}
  for _,r in ipairs(view.rules or {}) do
    if (kind==nil or r.kind==kind) and ruleOn(view, r) then
      local by = r.by
      if r.kind=='control' then by = r.side or 'rebel' end
      if forSide(by, side) then out[#out+1] = r end
    end
  end
  return out
end

local function groupPieces(ctx)
  local s, side = ctx.s, ctx.side
  local out = {}
  local gids = {}
  for gid in pairs(s.groups or {}) do gids[#gids+1] = gid end
  table.sort(gids)
  local order = {}
  for i,fid in ipairs(s.order or {}) do order[fid] = i end
  for _,gid in ipairs(gids) do
    local g = s.groups[gid]
    local figs = {}
    for _,fid in ipairs(g.figures or {}) do
      local f = s.figures[fid]
      if f and f.alive and f.side==side and not E.isObject(f) then figs[#figs+1] = fid end
    end
    if #figs>0 then
      local f = s.figures[figs[1]]
      local prof = IARoles.profile(f, s)
      out[#out+1] = {id=gid, name=f.unit.name, acts=math.max(1, g.activations or 1), figures=figs, hero=T.isHero(f),
        profile=prof, roles=prof and prof.roles or {}, first=order[figs[1]] or 0}
    end
  end
  table.sort(out, function(a, b) if a.hero~=b.hero then return a.hero end return a.first<b.first end)
  for _,p in ipairs(out) do p.first = nil end
  return out
end

-- Objectives --------------------------------------------------------------------------------------------------------
local function add(ctx, o)
  local old = ctx.obj[o.id]
  if old then return old end
  o.needs = o.needs or {}
  o.value = o.value or 0
  o.progress = o.progress or 0
  if o.progress>=1 then o.progress = 1 end
  ctx.obj[o.id] = o
  ctx.objectives[#ctx.objectives+1] = o
  return o
end

local doorNode, gated, jobNodes, allNode, carrierNode = nil, nil, nil, nil, nil

-- A node at a place behind closed doors needs the last door on the way; each door needs the one before it.
function gated(ctx, o)
  if not o.place or #o.place==0 then return o end
  local door, never = gateOf(ctx, o.place, o.opens)
  if door and door~=o.target then
    local d = doorNode(ctx, door)
    if d and d.id~=o.id then addOnce(o.needs, d.id) end -- a step never needs itself
  elseif never and not o.impossible then
    o.impossible, o.why = true, 'cannot be walked to'
  end
  return o
end

-- How this side gets door id open: an action (unlocked), a test or an interaction, an unlock first, or attacks.
function doorNode(ctx, id)
  local s, side = ctx.s, ctx.side
  if not s.doors[id] then return nil end
  for _,k in ipairs({'open:', 'interact:', 'destroy:'}) do if ctx.obj[k..id] then return ctx.obj[k..id] end end
  local place = squaresOfThing(ctx, id)
  local allow = s.allow and s.allow[id]
  local mine = allow
  if type(allow)=='table' and allow[side]~=nil then mine = allow[side] end
  local open = s.doors[id].open
  local o = nil
  -- interactions or tests that open it
  local opener = nil
  for _,r in ipairs(activeRules(ctx.view, side, 'interact')) do
    local opens = r.opens
    local namesIt = false
    for _,t in ipairs(list(r.target)) do if t==id or t=='door' then namesIt = true end end
    if type(opens)=='table' then for tid,dd in pairs(opens) do if has(list(dd), id) or dd==id then opener = opener or {rule=r, at=tid} end end
    elseif opens==id then opener = opener or {rule=r, at=r.target} end
    if namesIt and not r.carrying then opener = opener or {rule=r, at=id} end
    if r.carrying and namesIt then opener = opener or {rule=r, at=id, carrying=r.carrying} end
    -- an interaction with a choice that opens a door next to its target (The Source: lead the officer to it)
    for _,op in ipairs(r.options or {}) do
      for _,ef in ipairs(op.effects or {}) do
        if ef.kind=='openDoor' and (ef.door==id or (type(ef.door)=='table' and ef.door.near)) then
          opener = opener or {rule=r, at=targetsOf(ctx, r.target)[1] or r.target, near=true}
        end
      end
    end
  end
  if type(mine)=='table' and mine.test then opener = opener or {rule={id='allow:'..id, test=mine.test, by=mine.by or mine.test.by}, at=id} end
  local unlock = nil
  for _,r in ipairs(activeRules(ctx.view, side, 'interact')) do if r.unlocks==id then unlock = r end end
  local obj = s.objects and s.objects[id]
  local attackable = obj and obj.alive and (obj.by==side or obj.by=='any')
  local locked = mine==false or (type(mine)=='table' and (mine.figures or mine.carrier) and true or false)
  if not locked or open then
    o = {id='open:'..id, kind='open', target=id, name='open '..id, place=place, progress=open and 1 or 0}
  elseif type(mine)=='table' and mine.figures and not opener then
    -- locked to all but named figures (Sorry About the Mess: Han opens the Garage door as usual)
    local by = {}
    for fid,yes in pairs(mine.figures) do if yes then by[#by+1] = fid end end
    table.sort(by)
    o = {id='open:'..id, kind='open', target=id, name='open '..id, place=place, by=by}
  elseif opener and opener.at==id then
    o = {id='interact:'..id, kind='interact', target=id, name=id, place=place, test=opener.rule.test, by=opener.rule.by,
      rule=opener.rule.id, opens=id, carrying=opener.carrying}
  elseif opener then
    -- a terminal elsewhere opens it: the interaction is the step, at the terminal
    local at = opener.at
    local tplace = squaresOfThing(ctx, at)
    o = {id='interact:'..at, kind='interact', target=at, name=at, place=tplace, test=opener.rule.test, by=opener.rule.by,
      rule=opener.rule.id, opens=id}
    if ctx.obj[o.id] then return ctx.obj[o.id] end
  elseif unlock then
    o = {id='open:'..id, kind='open', target=id, name='open '..id, place=place, progress=0}
  elseif attackable then
    o = {id='destroy:'..id, kind='destroy', target=id, name=id, place=place,
      progress=(obj.damage or 0)/math.max(1, T.stat(obj, 'health'))}
  elseif type(mine)=='table' and mine.carrier then
    -- open as usual by a figure carrying a token (The Spice Job's keycard)
    o = {id='open:'..id, kind='open', target=id, name='open '..id, place=place, carrying=mine.carrier}
  elseif side=='rebel' then
    -- locked with no way the rules give: assumed to open once the mission's other jobs are done (Indebted's cell
    -- door), settled when every objective exists (finish). The Rebels' way in only: the Empire guards from outside.
    o = {id='open:'..id, kind='open', target=id, name='open '..id, place=place,
      assumed=id..': locked with no way in the rules; assumed to open once the mission jobs are done'}
    ctx.pendingDoors[#ctx.pendingDoors+1] = o
  else
    o = {id='open:'..id, kind='open', target=id, name='open '..id, place=place, impossible=true,
      why='locked, with no way '..side..' knows of'}
  end
  o = add(ctx, o)
  if o.carrying and o.progress<1 then
    -- take what it needs: on the board, or from the figures carrying the rule's face-down tokens (which one holds it
    -- is secret, so each is equally likely)
    local tk = carrierNode(ctx, o.carrying)
    if tk then addOnce(o.needs, tk.id) end
  end
  if unlock and o.kind=='open' and not open then
    -- the unlocking interaction (Target of Opportunity's terminal test): done once the door is no longer locked
    local tgt = targetsOf(ctx, unlock.target)[1] or unlock.target
    local u = add(ctx, {id='interact:'..tgt, kind='interact', target=tgt, name=tgt, place=squaresOfThing(ctx, tgt),
      test=unlock.test, by=unlock.by, rule=unlock.id, unlocks=id, progress=locked and 0 or 1})
    u.unlocks = u.unlocks or id
    gated(ctx, u)
    addOnce(o.needs, u.id)
  end
  -- what it is on the near side of: the door itself is worked from whichever side is reachable
  local rs = {}
  for k in pairs(s.map.doors[id].squares) do local r = ctx.regionOf[k] if r then addOnce(rs, r) end end
  local near = false
  for _,r in ipairs(rs) do if has(ctx.startRegions, r) then near = true end end
  if not near then
    local best = nil
    for _,r in ipairs(rs) do
      if ctx.reached[r] and ctx.via[r] and ctx.via[r].door~=id then
        local n, rr = 0, r
        while ctx.via[rr] do n = n+1; rr = ctx.via[rr].from end
        if not best or n<best.n then best = {n=n, door=ctx.via[r].door} end
      end
    end
    if best then local d = doorNode(ctx, best.door) if d then addOnce(o.needs, d.id) end end
  end
  if o.place and o.kind=='interact' and o.target~=id then gated(ctx, o) end
  return o
end

-- Neutral figures of the side's own allegiance behind a closed door, named by a public rule: opening it frees them.
local function captivesBehind(ctx, doorId)
  local s = ctx.s
  local named = {}
  for _,r in ipairs(ctx.view.rules or {}) do
    if ruleOn(ctx.view, r) then for _,fid in ipairs(list(r.figure)) do named[fid] = true end end
  end
  local rs = ctx.doorLinks[doorId] or {}
  local out = {}
  for _,fid in ipairs(s.order or {}) do
    local f = s.figures[fid]
    if f.alive and f.side=='neutral' and f.unit and f.unit.side==ctx.side and (named[fid] or named[f.group]) then
      for _,r in ipairs(regionsOf(ctx, T.squaresOf(f))) do
        if has(rs, r) and not has(ctx.startRegions, r) then addOnce(out, fid) end
      end
    end
  end
  return out
end

-- The node for one ending's condition (or an alternative of it): its goal id, after making what it needs.
local goalFor = nil

local function figureTargets(ctx, mt)
  local s = ctx.s
  local out = {}
  local want = mt.named or mt.figure or mt.group or mt.unit or mt.hero
  for _,fid in ipairs(s.order or {}) do
    local f = s.figures[fid]
    if f.alive and not E.isObject(f) then
      local hit = false
      if want then hit = f.id==want or f.group==want or (f.unit and f.unit.id==want)
      elseif mt.side then hit = f.side==mt.side end
      if hit then out[#out+1] = fid end
    end
  end
  return out
end

local function huntNode(ctx, ids, label)
  local s = ctx.s
  if #ids==0 then
    return add(ctx, {id='hunt:'..label, kind='hunt', name=label, figures={}, impossible=true, why=label..' is not on the board'})
  end
  local hp, dmg, place = 0, 0, {}
  for _,fid in ipairs(ids) do
    local f = s.figures[fid]
    hp = hp+T.stat(f, 'health'); dmg = dmg+(f.damage or 0)
    for _,sq in ipairs(T.squaresOf(f)) do place[#place+1] = sq end
  end
  local o = add(ctx, {id='hunt:'..label, kind='hunt', name=label, figures=ids, place=place, progress=hp>0 and dmg/hp or 0})
  return gated(ctx, o)
end

-- A node of kind 'all': n of the listed objectives done (all of them when n is nil).
function allNode(ctx, id, name, ids, n)
  local o = ctx.obj[id]
  if o then return o end
  local done, need = 0, n or #ids
  local picked = {}
  for _,x in ipairs(ids) do if ctx.obj[x] and ctx.obj[x].progress>=1 then done = done+1 end end
  for _,x in ipairs(ids) do
    if #picked<need and ctx.obj[x] and ctx.obj[x].progress<1 then picked[#picked+1] = x end
  end
  local progress = need>0 and math.min(1, done/need) or 1
  o = add(ctx, {id=id, kind='all', name=name, needs=picked, of=ids, count=need, progress=progress})
  if #picked+done<need then o.impossible, o.why = true, 'only '..(#picked+done)..' of '..need..' can be done' end
  return o
end

-- The objectives a counted ending's jobs are: the side's interactions (not those that open doors) and attackable
-- objects that are not doors. The tracker's counters move on events the side may not see, so which jobs count is
-- read from the public rules; recorded in the mission-needs note.
function jobNodes(ctx)
  if ctx.jobs then return ctx.jobs end
  ctx.jobsBusy = true
  local s, side = ctx.s, ctx.side
  local out = {}
  for _,r in ipairs(activeRules(ctx.view, side, 'interact')) do
    if not r.opens and not r.unlocks then
      for _,t in ipairs(targetsOf(ctx, r.target)) do
        if not s.map.doors[t] and not (s.figures[t] and s.figures[t].side==side) then
          local doneBy = (ctx.view.done or {})[t]
          local tk = s.tokens and s.tokens[t]
          local done = doneBy and true or (tk and tk.active==false)
          local o = add(ctx, {id='interact:'..t, kind='interact', target=t, name=t, place=squaresOfThing(ctx, t), test=r.test,
            by=r.by, rule=r.id, takes=r.takes, progress=done and 1 or 0})
          gated(ctx, o)
          out[#out+1] = o.id
        end
      end
    end
  end
  -- (S5) the places a control rule lets the Empire secure (Under Siege's capture sites): an Imperial figure standing on
  -- one at the end of a round secures it, so each is a stand job, and a counted ending counts them. The Rebel side's
  -- control rules are left as they were (S4's measured plans don't use them).
  if side=='imperial' then
    for _,r in ipairs(activeRules(ctx.view, side, 'control')) do
      for _,t in ipairs(targetsOf(ctx, r.target)) do
        local tk = s.tokens and s.tokens[t]
        if tk and tk.active~=false then
          local claimed = type(ctx.view.secured)=='table' and ctx.view.secured[t]==true
          local o = add(ctx, {id='stand:'..t, kind='stand', target=t, name='at '..t, place=squaresOfThing(ctx, t), control=r.id,
            progress=claimed and 1 or 0})
          gated(ctx, o)
          out[#out+1] = o.id
        end
      end
    end
  end
  for _,oid in ipairs(s.objectOrder or {}) do
    local ob = s.objects[oid]
    if ob.alive and not ob.door and not s.map.doors[oid] and (ob.by==side or ob.by=='any') then
      local o = add(ctx, {id='destroy:'..oid, kind='destroy', target=oid, name=oid, place=squaresOfThing(ctx, oid),
        progress=(ob.damage or 0)/math.max(1, T.stat(ob, 'health'))})
      gated(ctx, o)
      out[#out+1] = o.id
    end
  end
  -- nothing else: the doors a rule lets the side attack or open are its jobs (the mission made them so for a reason)
  if #out==0 and side=='rebel' then
    for _,id in ipairs(ctx.doorIds) do
      local ob = s.objects and s.objects[id]
      local named = ob and ob.alive and (ob.by==side or ob.by=='any')
      for _,r in ipairs(activeRules(ctx.view, side, 'interact')) do
        for _,t in ipairs(list(r.target)) do if t==id then named = true end end
      end
      if named and not s.doors[id].open then local d = doorNode(ctx, id) if d then out[#out+1] = d.id end end
    end
  end
  -- and failing that, any closed door the side can get open: the way on
  if #out==0 and side=='rebel' then
    for _,id in ipairs(ctx.doorIds) do
      if not s.doors[id].open then
        local d = doorNode(ctx, id)
        if d and not d.impossible then out[#out+1] = d.id end
      end
    end
  end
  ctx.jobs = out
  ctx.jobsBusy = nil
  return out
end

-- Taking a token: from the board, or from whichever figure carries it. When a rule deals tokens face down to figures,
-- which figure holds which is secret: the node is an interaction with any figure holding one of that rule's tokens,
-- one chance in as many as there are.
function carrierNode(ctx, token)
  local s = ctx.s
  local tk = s.tokens and s.tokens[token]
  if tk and tk.active~=false then
    return gated(ctx, add(ctx, {id='take:'..token, kind='take', target=token, name='take '..token, place={{tk.x, tk.y}}}))
  end
  local pool = nil
  for _,r in ipairs(ctx.view.rules or {}) do
    if ruleOn(ctx.view, r) and has(list(r.target), token) and r.takes then pool = list(r.target) end
  end
  for _,r in ipairs(ctx.view.rules or {}) do
    if r.kind=='carry' and has(list(r.tokens), token) and not pool then pool = list(r.tokens) end
  end
  pool = pool or {token}
  -- Secret face-down tokens go by neutral names in the Rebel view ('hidden-1' ...; IAView.rebel, opts.hidden), and a
  -- rule naming tokens the view doesn't show (the keycard, or 'hidden' where a lock named its carrier) means one of
  -- them, so every secret token stands for it, each as likely as the next (as player/rebel.lua reads it).
  local secret = {}
  for tid in pairs(s.tokens or {}) do if type(tid)=='string' and tid:match('^hidden%-%d+$') then secret[#secret+1] = tid end end
  table.sort(secret)
  local board = {}
  if #secret>0 then
    local unseen = true
    for _,t in ipairs(pool) do if (s.tokens or {})[t] and not t:match('^hidden%-%d+$') then unseen = false end end
    if unseen then
      pool = secret
      for _,tid in ipairs(secret) do
        local t = s.tokens[tid]
        if t.active~=false and t.x then board[#board+1] = {t.x, t.y} end
      end
    end
  end
  local holders, place = {}, {}
  for _,fid in ipairs(s.order or {}) do
    local f = s.figures[fid]
    if f.alive and f.carrying then
      local holds = false
      for _,t in ipairs(pool) do if f.carrying[t] then holds = true end end
      if holds and f.side~=ctx.side then holders[#holders+1] = fid; for _,sq in ipairs(T.squaresOf(f)) do place[#place+1] = sq end end
    end
  end
  for _,sq in ipairs(board) do place[#place+1] = sq end
  if #holders==0 and #board==0 then return nil end
  local o = add(ctx, {id='take:'..token, kind='take', target=token, name='take '..token, place=place, holders=holders,
    odds=1/#pool, by=ctx.side})
  return gated(ctx, o)
end

-- Sort node ids by how far the side's pieces are from them (nearest first), for "n of these".
local function nearest(ctx, ids)
  local far = {}
  for _,id in ipairs(ids) do
    local o = ctx.obj[id]
    local best = INF
    if o and o.place then
      for _,p in ipairs(ctx.pieces) do
        for _,fid in ipairs(p.figures) do
          local d = spacesTo(ctx, o, ctx.s.figures[fid])
          if d and d<best then best = d end
        end
      end
    end
    far[id] = best
  end
  local out = {}
  for i,id in ipairs(ids) do out[i] = id end
  table.sort(out, function(a, b) if far[a]~=far[b] then return far[a]<far[b] end return a<b end)
  return out
end

local function escapeNode(ctx, who, label, count)
  local s, side = ctx.s, ctx.side
  -- the way out and what must be carried, from the side's escape rules
  local rule = nil
  for _,r in ipairs(activeRules(ctx.view, side, 'escape')) do
    if who==nil or r.by==nil or r.by=='any' or r.by==who or has(list(r.by), who) or (who==side) then rule = rule or r end
  end
  local via = rule and rule.via or 'entrance'
  local place = squaresOfThing(ctx, via)
  if #place==0 then for _,t in ipairs(targetsOf(ctx, via)) do for _,sq in ipairs(squaresOfThing(ctx, t)) do place[#place+1] = sq end end end
  local o = add(ctx, {id='escape:'..label, kind='escape', name=label..' escapes', place=place, who=who~=side and who or nil,
    by=rule and rule.by, count=count or 1})
  if #place==0 then o.impossible, o.why = true, 'no way out on the board' end
  if rule and rule.carrying then
    local takes = {}
    for _,t in ipairs(targetsOf(ctx, rule.carrying)) do
      if s.tokens[t] and s.tokens[t].active~=false then
        local carryRule = nil
        for _,r in ipairs(activeRules(ctx.view, side, 'carry')) do if has(list(r.tokens), t) or has(list(r.tokens), s.tokens[t].kind) then carryRule = r end end
        local tk = add(ctx, {id='take:'..t, kind='take', target=t, name='take '..t, place=squaresOfThing(ctx, t),
          by=carryRule and carryRule.by or rule.by})
        gated(ctx, tk)
        takes[#takes+1] = tk.id
      end
    end
    -- already carried by one of the side's figures: nothing to take
    local carried = false
    local carriers = {}
    for _,fid in ipairs(s.order or {}) do
      local f = s.figures[fid]
      if f.alive and f.side==side and f.carrying then
        for _,t in ipairs(list(rule.carrying)) do if f.carrying[t] then carried = true; addOnce(carriers, fid) end end
      end
    end
    -- (S4) the one who carries it is the one who leaves: only a carrier escapes, and before anyone carries it a piece's
    -- way out goes by the token (rate's travel), so nobody waits at the exit empty-handed
    if carried then o.carriers = carriers else o.takes = takes end
    if not carried then for _,id in ipairs(takes) do addOnce(o.needs, id) end
      if #takes==0 then o.impossible, o.why = true, 'nothing to carry out is on the board' end
    end
  end
  -- a named figure who is not on the board: the mission's jobs are how it arrives (an assumption: see the chain)
  if who and who~=side then
    local present = #figureTargets(ctx, {named=who})>0
    if not present then
      o.assumed = who..' is not on the board: assumed to come from the mission\'s jobs'
      local jobs = jobNodes(ctx)
      if #jobs>0 then
        local a = allNode(ctx, 'all:find-'..who, 'find '..who, jobs, 1)
        addOnce(o.needs, a.id)
        a.enables = a.enables or {}
        a.enables[#a.enables+1] = {objective=o.id, add=1/(count or 1)}
      else o.impossible, o.why = true, who..' is not on the board' end
    end
  end
  return gated(ctx, o)
end

local function standNode(ctx, ids, label)
  local place = {}
  for _,t in ipairs(ids) do for _,sq in ipairs(squaresOfThing(ctx, t)) do place[#place+1] = sq end end
  local o = add(ctx, {id='stand:'..label, kind='stand', name='at '..label, place=place})
  if #place==0 then o.impossible, o.why = true, label..' is not on the board' end
  return gated(ctx, o)
end

function goalFor(ctx, c, e)
  local s, side = ctx.s, ctx.side
  if type(c)~='table' then return nil, 'no condition' end
  local mt = c.match or {}
  local on = c.on
  local need = nil
  -- a counted condition guarding it (Drawn In: all four stations down before the heroes depart)
  if type(c['if'])=='table' and c['if'].counter then
    local jobs = nearest(ctx, jobNodes(ctx))
    local n = c['if'].atLeast or #jobs
    need = allNode(ctx, 'all:'..c['if'].counter, c['if'].counter, jobs, math.min(n, #jobs) + math.max(0, n-#jobs))
  end
  local function withNeed(o) if o and need then addOnce(o.needs, need.id) end return o end
  if c.state then
    local st = c.state
    if st.all then
      local ids = {}
      for i,sub in ipairs(st.all) do
        local g = goalFor(ctx, {state=sub}, e)
        if g then ids[#ids+1] = g end
      end
      if #ids==1 then return ids[1] end
      return allNode(ctx, 'all:'..e.id, e.id, ids).id
    end
    if st.counter then
      local jobs = nearest(ctx, jobNodes(ctx))
      local n = st.atLeast or #jobs
      if st.atMost~=nil then n = #jobs end
      if n>ctx.set.jobs then n = ctx.set.jobs end
      return allNode(ctx, 'all:'..st.counter, st.counter, jobs, n).id
    end
    if st.figures or st.heroes then return nil, 'a board state the side cannot work towards' end
    return nil, 'a state condition not read yet'
  end
  if on=='destroyed' then
    local ids = targetsOf(ctx, c.object or c.all or mt.object or mt.kind or mt.target)
    local nodes = {}
    for _,t in ipairs(ids) do
      local ob = s.objects[t]
      if ob and ob.alive then
        local o = add(ctx, {id='destroy:'..t, kind='destroy', target=t, name=t, place=squaresOfThing(ctx, t),
          progress=(ob.damage or 0)/math.max(1, T.stat(ob, 'health'))})
        if not (ob.by==side or ob.by=='any') then o.impossible, o.why = true, side..' may not attack '..t end
        gated(ctx, o)
        nodes[#nodes+1] = o.id
      end
    end
    if #nodes==0 then return nil, 'nothing left to destroy' end
    if #nodes==1 and not c.count then return withNeed(ctx.obj[nodes[1]]).id end
    return withNeed(allNode(ctx, 'all:'..e.id, e.id, nearest(ctx, nodes), c.count)).id
  elseif on=='interacted' then
    local t = mt.target or mt.kind
    local ids = targetsOf(ctx, t)
    local rule = nil
    for _,r in ipairs(activeRules(ctx.view, side, 'interact')) do
      for _,x in ipairs(list(r.target)) do if x==t or has(ids, x) then rule = rule or r end end
    end
    local id = ids[1] or t
    local o = add(ctx, {id='interact:'..id, kind='interact', target=id, name=id, place=squaresOfThing(ctx, id),
      test=rule and rule.test, by=rule and rule.by or mt.side, rule=rule and rule.id, carrying=rule and rule.carrying})
    if not rule then o.why = 'no rule for it switched on yet' end
    if rule and rule.carrying then
      for _,tk in ipairs(targetsOf(ctx, rule.carrying)) do
        if s.tokens[tk] then local n = add(ctx, {id='take:'..tk, kind='take', target=tk, name='take '..tk, place=squaresOfThing(ctx, tk), by=rule.by})
          gated(ctx, n); addOnce(o.needs, n.id) end
      end
    end
    if #o.place==0 then o.impossible, o.why = true, tostring(id)..' is not on the board' end
    return withNeed(gated(ctx, o)).id
  elseif on=='escaped' then
    local who = mt.named or mt.unit or mt.figure or mt.side or side
    return withNeed(escapeNode(ctx, who, tostring(who), c.count)).id
  elseif on=='heroesAt' then
    local ids = targetsOf(ctx, mt.target or mt.kind)
    if mt.colour then
      local keep = {}
      for _,t in ipairs(ids) do local tk = s.tokens[t] if not tk or tk.colour==mt.colour then keep[#keep+1] = t end end
      ids = keep
    end
    if #ids==0 and mt.target then ids = {mt.target} end
    return withNeed(standNode(ctx, ids, tostring(mt.target or mt.kind))).id
  elseif on=='secured' then
    local ids = targetsOf(ctx, c.all or mt.target or mt.kind)
    local nodes = {}
    for _,t in ipairs(ids) do nodes[#nodes+1] = standNode(ctx, {t}, t).id end
    if #nodes==0 then return nil, 'nothing to secure on the board' end
    if #nodes==1 then return withNeed(ctx.obj[nodes[1]]).id end
    return withNeed(allNode(ctx, 'all:'..e.id, e.id, nodes, c.count)).id
  elseif on=='defeated' or on=='damaged' or on=='heroWithdrawn' then
    local ids = figureTargets(ctx, mt)
    local label = tostring(mt.named or mt.unit or mt.figure or mt.group or mt.hero or mt.target or 'foe')
    if on=='damaged' and #ids==0 then ids = figureTargets(ctx, {named=mt.target}) end
    if c.count and #ids>c.count then ids = {table.unpack(ids, 1, c.count)} end
    return withNeed(huntNode(ctx, ids, label)).id
  elseif on=='allDefeated' then
    local ids = {}
    for _,fid in ipairs(s.order or {}) do
      local f = s.figures[fid]
      if f.alive and not E.isObject(f) and f.side==(mt.side or other(side)) then ids[#ids+1] = fid end
    end
    return withNeed(huntNode(ctx, ids, 'every '..(mt.side or other(side)))).id
  elseif on=='tokenTaken' then
    local ids = targetsOf(ctx, mt.kind or mt.target)
    local rule = nil
    for _,r in ipairs(activeRules(ctx.view, side, 'interact')) do
      for _,x in ipairs(list(r.target)) do if x==(mt.kind or mt.target) then rule = rule or r end end
    end
    local nodes = {}
    for _,t in ipairs(ids) do
      local o = add(ctx, {id='interact:'..t, kind='interact', target=t, name=t, place=squaresOfThing(ctx, t),
        test=rule and rule.test, by=rule and rule.by, rule=rule and rule.id, takes=true})
      gated(ctx, o)
      nodes[#nodes+1] = o.id
    end
    if #nodes==0 then return nil, 'no tokens left' end
    return withNeed(allNode(ctx, 'all:'..e.id, e.id, nearest(ctx, nodes), c.count)).id
  elseif on=='endOfRound' then
    if c.round then
      local o = add(ctx, {id='hold', kind='hold', name='hold to round '..c.round, deadline=c.round,
        progress=math.max(0, math.min(1, (ctx.now-1)/c.round))})
      return withNeed(o).id
    end
    if need then return need.id end
    return nil, 'an end of round with no round'
  elseif on=='heroesWounded' or on=='heroesWithdrawn' then
    if side~='imperial' then return nil, 'the heroes wounded is the Empire\'s' end
    local heroes, wounded, place = 0, 0, {}
    for _,fid in ipairs(s.order or {}) do
      local f = s.figures[fid]
      if T.isHero(f) then
        heroes = heroes+1
        if f.wounded or not f.alive then wounded = wounded+1 else for _,sq in ipairs(T.squaresOf(f)) do place[#place+1] = sq end end
      end
    end
    local o = add(ctx, {id='wound-all', kind='wound-all', name='wound every hero', place=place,
      progress=heroes>0 and wounded/heroes or 0})
    return withNeed(o).id
  end
  return nil, 'a condition not read yet: '..tostring(on)
end

-- Every ending of the side, as a chain: the goal, its steps in order (needs first) and the enablers before them.
local function chainOf(ctx, goal)
  local steps, seen = {}, {}
  local function visit(id, depth)
    if seen[id] or depth>64 then return end
    local o = ctx.obj[id]
    if not o then return end
    seen[id] = true
    for _,n in ipairs(o.needs) do visit(n, depth+1) end
    if o.progress<1 then steps[#steps+1] = id end
  end
  visit(goal, 0)
  -- enablers: objectives not in the chain whose enables name a step in it
  local with = {}
  for _,o in ipairs(ctx.objectives) do
    if not seen[o.id] and o.progress<1 then
      for _,en in ipairs(o.enables or {}) do if seen[en.objective] and (en.add or 0)>0 or (seen[en.objective] and (en.factor or 1)>1) then addOnce(with, o.id) end end
    end
  end
  local all, seen2 = {}, {}
  local function visit2(id, depth)
    if seen2[id] or depth>64 then return end
    local o = ctx.obj[id]
    if not o then return end
    seen2[id] = true
    for _,n in ipairs(o.needs) do visit2(n, depth+1) end
    if o.progress<1 then all[#all+1] = id end
  end
  for _,w in ipairs(with) do visit2(w, 0) end
  visit2(goal, 0)
  return steps, with, all
end

-- Rates ---------------------------------------------------------------------------------------------------------------
local ADDITIVE = {destroy=true, hunt=true, ['wound-all']=true}
local function bandOf(f)
  local w = f.unit.attack
  if w and w.type=='ranged' then return 3 end
  return 1
end
local function workReach(ctx, f, o)
  local k = o.kind
  if k=='destroy' or k=='hunt' or k=='wound-all' then
    local w = f.unit.attack
    if not w then return 0 end
    if w.type=='ranged' then return ctx.set.rangedReach end
    return w.reach and 2 or 1
  end
  if k=='escape' or k=='hold' or k=='all' then return 0 end
  return 1
end
local function attackable(side, t)
  if E.isObject(t) then return t.by==side or t.by=='any' end
  return t.side~=side and t.side~='neutral'
end
local function figureRate(ctx, f, o)
  local s, side = ctx.s, ctx.side
  local k = o.kind
  if o.impossible then return 0 end
  if k=='destroy' then
    local t = s.objects[o.target] or s.figures[o.target]
    if not t or not t.alive or not attackable(side, t) or not f.unit.attack then return 0 end
    return E.dealt(s, f, t, bandOf(f)).ev/math.max(1, T.stat(t, 'health'))
  elseif k=='hunt' then
    local hp, best = 0, 0
    for _,fid in ipairs(o.figures or {}) do
      local t = s.figures[fid]
      if t and t.alive then
        hp = hp+T.stat(t, 'health')
        if f.unit.attack and attackable(side, t) then local ev = E.dealt(s, f, t, bandOf(f)).ev if ev>best then best = ev end end
      end
    end
    return hp>0 and best/hp or 0
  elseif k=='wound-all' then
    local hp, best = 0, 0
    for _,fid in ipairs(s.order or {}) do
      local t = s.figures[fid]
      if T.isHero(t) and t.alive and not t.wounded then
        hp = hp+math.max(1, T.stat(t, 'health')-(t.damage or 0))
        if f.unit.attack then local ev = E.dealt(s, f, t, bandOf(f)).ev if ev>best then best = ev end end
      end
    end
    return hp>0 and best/hp or 0
  elseif k=='interact' or k=='take' then
    if not fits(o.by, f, side) then return 0 end
    if T.isHero(f)==false and o.test and not f.unit.elite then return 0 end
    local p = testChance(ctx, f, o.test, o.target)*(o.odds or 1)
    return 1-(1-p)^2
  elseif k=='open' or k=='stand' or k=='protect' then
    if o.by and not fits(o.by, f, side) then return 0 end
    return 1
  elseif k=='escape' then
    if o.carriers and not has(o.carriers, f.id) then return 0 end
    if o.who and not fits(o.who, f, side) then return 0 end
    if o.by and not fits(o.by, f, side) then return 0 end
    return 1/math.max(1, o.count or 1)
  elseif k=='hold' then
    local left = (o.deadline or ctx.now)-ctx.now+1
    if left<=0 then return 0 end
    return (1-o.progress)/left
  elseif k=='all' then
    return 1000
  end
  return 0
end

-- The expected loss a round for figure f standing at objective o's place, from the opposing figures that can reach it.
local function danger(ctx, f, o)
  if not o.place or #o.place==0 then return 0 end
  local s = ctx.s
  local d = distTo(ctx, o)
  local ev = 0
  for _,fid in ipairs(s.order or {}) do
    local e = s.figures[fid]
    if e.alive and not E.isObject(e) and e.side==other(ctx.side) and e.unit.attack then
      local best = nil
      for _,sq in ipairs(T.squaresOf(e)) do local v = d[key(sq[1], sq[2])] if v and (not best or v<best) then best = v end end
      local w = e.unit.attack
      local r = (w.type=='ranged' and ctx.set.threatReach or (w.reach and 2 or 1))+(T.stat(e, 'speed') or 4)
      if best and best<=r then ev = ev+E.dealt(s, e, f, bandOf(e)).ev end
    end
  end
  -- the opposing side's fire is spread over the side's figures, not all on this one
  local own = 0
  for _,p in ipairs(ctx.pieces) do own = own+#p.figures end
  local left = math.max(1, T.stat(f, 'health')-(f.damage or 0))
  return math.min(1, ev/math.max(1, own)/left)*ctx.set.wound
end

local function pieceRate(ctx, p, o, from)
  local s = ctx.s
  local rate, travel, risk, n = 0, INF, 0, 0
  local miss = 1
  local fromObj = from and ctx.obj[from] or nil
  for _,fid in ipairs(p.figures) do
    local f = s.figures[fid]
    local r = figureRate(ctx, f, o)
    if r>0 then
      local spaces = nil
      if o.kind=='hold' or o.kind=='all' then spaces = 0
      elseif fromObj and fromObj.place and #fromObj.place>0 then
        local d = distTo(ctx, o)
        for _,sq in ipairs(fromObj.place) do local v = d[key(sq[1], sq[2])] if v and (not spaces or v<spaces) then spaces = v end end
      elseif o.kind=='escape' and o.takes and ctx.obj[o.takes[1]] and (ctx.obj[o.takes[1]].place or {})[1] then
        -- nobody carries what it needs yet: the way out goes by the token
        local tk = ctx.obj[o.takes[1]]
        local a = spacesTo(ctx, tk, f)
        local d, b = distTo(ctx, o), nil
        for _,sq in ipairs(tk.place) do local v = d[key(sq[1], sq[2])] if v and (not b or v<b) then b = v end end
        if a and b then spaces = a+b end
      else spaces = spacesTo(ctx, o, f) end
      if spaces then
        local speed = math.max(1, T.stat(f, 'speed') or 4)
        local tr = math.max(0, spaces-workReach(ctx, f, o))/(2*speed)
        if tr<travel then travel = tr end
        if ADDITIVE[o.kind] then rate = rate+r
        elseif o.kind=='interact' or o.kind=='take' then miss = miss*(1-r); rate = 1-miss
        elseif r>rate then rate = r end
        risk = risk+danger(ctx, f, o)
        n = n+1
      end
    end
  end
  if n==0 then
    -- no figure of it can work on this: idle there, but still exposed, so a plan leaves it in reserve instead
    local idle = 0
    if o.place and #o.place>0 then for _,fid in ipairs(p.figures) do idle = idle+danger(ctx, s.figures[fid], o) end end
    return 0, 0, idle
  end
  return rate, travel, risk
end

-- Building one side's situation ----------------------------------------------------------------------------------------
local function derive(view, side, set, opts)
  opts = opts or {}
  local s = view.state
  assert(s, 'a view with a board (view.state)')
  local ctx = {view=view, side=side, s=s, set=set, obj={}, objectives={}, dist={}, now=view.round or s.round or 1,
    chains={}, unknown={}, pendingDoors={}}
  -- the board with every door open, for walking distances (doors are steps of their own)
  local doors = {}
  for id in pairs(s.doors or {}) do doors[id] = {open=true} end
  ctx.open = {map=s.map, doors=doors}
  ctx.pieces = groupPieces(ctx)
  regions(ctx)
  reach(ctx)
  -- the endings this side plays for
  for _,e in ipairs(view.endings or {}) do
    if e.winner==side and (opts.live==nil or opts.live(e)) then
      local alts = {}
      if e.when and e.when.any then alts = e.when.any else alts = {e.when} end
      local best = nil
      for i,c in ipairs(alts) do
        local g, why = goalFor(ctx, c, e)
        if g then
          local o = ctx.obj[g]
          local steps, with, all = chainOf(ctx, g)
          local ch = {ending=e.id, goal=g, steps=all, chain=steps, with=with, hidden=e.hidden, why=why}
          if not best then best = ch end
          ch.alternative = i
          if o.value<set.ending then o.value = set.ending end
          ctx.chains[e.id..'#'..i] = ch
        end
      end
      if best then ctx.chains[e.id] = best else ctx.chains[e.id] = {ending=e.id, steps={}, reachable=false, why='no goal could be read'} end
    end
  end
  -- doors with the side's own captives behind them: opening one is an enabler, whatever the endings name
  for _,id in ipairs(ctx.doorIds) do
    if ctx.doorLinks[id] and #captivesBehind(ctx, id)>0 then doorNode(ctx, id) end
  end
  return ctx
end

-- Values, enablers and reachability, once every objective exists.
local function finish(ctx)
  local set = ctx.set
  -- doors assumed to open once the mission's jobs are done: those jobs, less any behind the door itself
  for _,o in ipairs(ctx.pendingDoors) do
    local jobs = {}
    for _,j in ipairs(jobNodes(ctx)) do
      local jo = ctx.obj[j]
      if j~=o.id and not has(jo.needs, o.id) then jobs[#jobs+1] = j end
    end
    if #jobs>0 then
      local a = allNode(ctx, 'all:jobs:'..o.target, 'the mission jobs', jobs)
      addOnce(o.needs, a.id)
    else
      o.impossible, o.why, o.assumed = true, 'locked, with no way '..ctx.side..' knows of', nil
    end
  end
  -- freed captives: an enabler on everything they can work on
  for _,o in ipairs(ctx.objectives) do
    if (o.kind=='open' or o.kind=='destroy' or o.kind=='interact') and ctx.s.map.doors[o.target] and o.progress<1 then
      local freed = captivesBehind(ctx, o.target)
      if #freed>0 then
        o.frees = freed
        o.enables = o.enables or {}
        for _,t in ipairs(ctx.objectives) do
          if t~=o and t.kind~='hold' and t.kind~='all' then
            local sum = 0
            for _,fid in ipairs(freed) do
              local f = ctx.s.figures[fid]
              local was = f.side
              f.side = ctx.side
              local ok, r = pcall(figureRate, ctx, f, t)
              f.side = was
              if ok then sum = sum+r end
            end
            if sum>0 then o.enables[#o.enables+1] = {objective=t.id, add=sum} end
          end
        end
      end
    end
  end
  -- values: each ending's goal, and a share for every other step on a chain (the enablers included)
  for _,ch in pairs(ctx.chains) do
    if ch.goal then
      local _, with, all = chainOf(ctx, ch.goal)
      ch.with, ch.steps = with, all
      for _,id in ipairs(all) do
        local o = ctx.obj[id]
        if id~=ch.goal and o.kind~='all' and o.value<set.ending*set.step then o.value = set.ending*set.step end
      end
    end
  end
  -- reachable: every step workable by some piece, or raised by an enabler on the chain
  local function workable(id, onChain)
    local o = ctx.obj[id]
    if o.impossible then return false, id..': '..tostring(o.why) end
    if o.kind=='all' then return true end
    for _,p in ipairs(ctx.pieces) do
      local r = pieceRate(ctx, p, o, nil)
      if r>0 then return true end
    end
    for _,x in ipairs(onChain) do
      for _,en in ipairs(ctx.obj[x].enables or {}) do if en.objective==id and (en.add or 0)>0 then return true end end
    end
    return false, id..': no piece can work on it'
  end
  for name,ch in pairs(ctx.chains) do
    if ch.goal then
      local ok, why = true, nil
      for _,id in ipairs(ch.steps) do
        local w, y = workable(id, ch.steps)
        if not w then ok, why = false, y break end
      end
      ch.reachable, ch.why = ok, why or ch.why
      if ok then ch.why = nil end
      for _,id in ipairs(ch.steps) do if ctx.obj[id].assumed then ch.assumed = ctx.obj[id].assumed end end
    end
  end
  -- an ending with alternatives takes its first reachable one
  for name,ch in pairs(ctx.chains) do
    if not name:find('#') then
      for i=1,8 do
        local alt = ctx.chains[name..'#'..i]
        if alt and alt.reachable and not ch.reachable then ctx.chains[name] = alt end
      end
    end
  end
end

-- The Empire's guards: one on each place the Rebels' live chains need, raising its hold on the clock.
local function protects(ctx, iv)
  local rctx = derive(iv, 'rebel', ctx.set, {live=function(e) return not e.hidden or e.revealed end})
  finish(rctx)
  local names = {}
  for name in pairs(rctx.chains) do if not name:find('#') then names[#names+1] = name end end
  table.sort(names)
  for _,name in ipairs(names) do
    local ch = rctx.chains[name]
    for _,id in ipairs(ch.steps or {}) do
      local ro = rctx.obj[id]
      if ro.place and #ro.place>0 and ro.kind~='hold' then
        local o = ctx.obj['protect:'..id]
        if not o then
          -- a guard stands on the approach, so it needs no door of its own opened
          o = add(ctx, {id='protect:'..id, kind='protect', name='guard '..tostring(ro.name), place=ro.place, of=id,
            value=ctx.set.ending*ctx.set.protect})
          if ctx.obj.hold then o.enables = {{objective='hold', factor=ctx.set.protectFactor}} end
        end
      end
    end
  end
  return rctx
end

local function templatesFor(ctx)
  local out = {}
  local names = {}
  for name,ch in pairs(ctx.chains) do if not name:find('#') and ch.goal then names[#names+1] = name end end
  table.sort(names)
  -- the piece with the best rate on a chain's first step, to be screened
  local function runner(first)
    local o = first and ctx.obj[first]
    if not o then return nil end
    local best, id = 0, nil
    for _,p in ipairs(ctx.pieces) do local r = pieceRate(ctx, p, o, nil) if r>best then best, id = r, p.id end end
    return id
  end
  for _,name in ipairs(names) do
    local ch = ctx.chains[name]
    local r = runner(ch.steps[1])
    local support = {}
    if r and #ctx.pieces>1 then support[1] = {task='screen', target=r} end
    if ctx.obj[ch.goal].kind=='hold' then
      out[#out+1] = {id='hold:'..name, name='hold out', goal=ch.goal, support=support}
      local guards = {}
      for _,o in ipairs(ctx.objectives) do if o.kind=='protect' and o.progress<1 then guards[#guards+1] = o.id end end
      if #guards>0 then
        table.sort(guards)
        out[#out+1] = {id='screen:'..name, name='screen the objective', goal=ch.goal, with=guards, support=support}
      end
    else
      out[#out+1] = {id='rush:'..name, name='rush', goal=ch.goal, support=support}
      if #ch.with>0 then out[#out+1] = {id='enable:'..name, name='enable then rush', goal=ch.goal, with=ch.with, support=support} end
    end
  end
  if ctx.obj['wound-all'] and not has(names, 'wound-all') then
    local seen = false
    for _,t in ipairs(out) do if t.goal=='wound-all' then seen = true end end
    if not seen then out[#out+1] = {id='focus', name='focus a hero', goal='wound-all'} end
  end
  -- jobs, when no ending can be worked on now: the mission's own interactions and objects, nearest first
  local any = false
  for _,name in ipairs(names) do if ctx.chains[name].reachable then any = true end end
  if not any then
    local jobs = nearest(ctx, jobNodes(ctx))
    for i,id in ipairs(jobs) do
      if i>4 then break end
      local o = ctx.obj[id]
      if o.value<ctx.set.ending*ctx.set.step then o.value = ctx.set.ending*ctx.set.step end
      out[#out+1] = {id='job:'..id, name='a job of the mission', goal=id}
    end
  end
  return out
end

local function featuresOf(ctx)
  local s = ctx.s
  local f = {side=ctx.side, doors={}, tokens={}, objects={}, points={}, regions=ctx.regionCount, chains=ctx.chains}
  for _,id in ipairs(ctx.doorIds) do
    local o = ctx.obj['open:'..id] or ctx.obj['destroy:'..id] or ctx.obj['interact:'..id]
    f.doors[id] = {open=s.doors[id].open, how=o and o.kind or nil, objective=o and o.id or nil}
  end
  for tid,tk in pairs(s.tokens or {}) do if tk.active~=false then f.tokens[tid] = {kind=tk.kind, colour=tk.colour, at=key(tk.x, tk.y)} end end
  for _,oid in ipairs(s.objectOrder or {}) do
    local o = s.objects[oid]
    if o.alive then f.objects[oid] = {kind=o.kind, by=o.by, health=T.stat(o, 'health'), damage=o.damage} end
  end
  for _,q in ipairs(s.map.points or {}) do
    if q.kind=='entrance' or q.kind=='deployment' then f.points[#f.points+1] = {id=q.id, kind=q.kind, colour=q.colour, at=key(q.x, q.y)} end
  end
  return f
end

-- Names in words, for the explanation lines ('open:cell-door' is 'the cell door').
local function words(id) return 'the '..tostring(id):gsub('%-', ' ') end
local function nameObjectives(ctx)
  for _,o in ipairs(ctx.objectives) do
    local k = o.kind
    if k=='interact' or k=='open' or k=='destroy' or k=='take' then o.name = words(o.target)
    elseif k=='stand' then o.name = 'at '..words(tostring(o.id):gsub('^stand:', ''))
    elseif k=='escape' then o.name = 'the way out'
    elseif k=='hunt' or k=='all' then o.name = (tostring(o.name):gsub('%-', ' '))
    elseif k=='protect' then o.name = 'guard '..words(tostring(o.of):gsub('^[%a%-]+:', ''))
    end
  end
end

-- Read a view once: everything the adapter's calls give.
local function read(view, side, set)
  local ctx = derive(view, side, set)
  -- the Rebels' situation as the Empire sees it, kept for the Imperial plan (S5: who the Rebels' runner is)
  if side=='imperial' then ctx.rebel = protects(ctx, view) end
  finish(ctx)
  nameObjectives(ctx)
  -- the clock: the earliest round limit in the endings the side knows of
  local deadline = nil
  for _,e in ipairs(view.endings or {}) do
    local function walk(c)
      if type(c)~='table' then return end
      if c.any then for _,x in ipairs(c.any) do walk(x) end return end
      if c.on=='endOfRound' and c.round and not (e.hidden and not e.revealed) then
        if not deadline or c.round<deadline then deadline = c.round end
      end
    end
    walk(e.when)
  end
  ctx.deadline = deadline
  for _,o in ipairs(ctx.objectives) do if deadline and not o.deadline then o.deadline = deadline end end
  ctx.templates = templatesFor(ctx)
  -- (S5) the Rebels' situation the Empire keeps gets the same clock and its own templates, so the Imperial plan can
  -- estimate when the Rebels would finish (imperial-plan.lua)
  if ctx.rebel then
    nameObjectives(ctx.rebel)
    ctx.rebel.deadline = deadline
    for _,o in ipairs(ctx.rebel.objectives) do if deadline and not o.deadline then o.deadline = deadline end end
    ctx.rebel.templates = templatesFor(ctx.rebel)
  end
  ctx.features = featuresOf(ctx)
  if side=='imperial' then
    local h = view.hidden or {}
    ctx.features.gm = {reserved=deep(h.reserved or {}), events=deep(h.events or {}), hand=deep(h.hand or {}),
      threat=view.threat, threatLevel=view.threatLevel, points=deep(view.points or {})}
  end
  -- what the plan isn't counting: unmodelled abilities and cards, and links the graph guessed
  for _,p in ipairs(ctx.pieces) do for _,u in ipairs(p.profile and p.profile.unknown or {}) do addOnce(ctx.unknown, p.id..': '..u) end end
  for _,ch in pairs(ctx.chains) do if ch.assumed then addOnce(ctx.unknown, ch.assumed) end end
  table.sort(ctx.unknown)
  return ctx
end

-- The floor's intent terms (S4) ---------------------------------------------------------------------------------------
-- S.steer(intent, option, settings) -> the points the floor adds to one option for one piece's intent. Pure: the intent
-- is a seat's copy (IARebelPlan.team: task, weight, object, place, figures) and the option a description the floor
-- builds from what it already computes, so it needs no planner state:
--   {type='place', spaces=n}   standing at a square n spaces (walking) from the intent's place, less the work's reach;
--                              for a screen, n spaces from the piece it screens
--   {type='interact', target=} an interaction with that target (a terminal, door, token or figure id)
--   {type='attack', target=, ev=, threatens=}  an attack expecting ev damage; threatens: the target could attack the
--                              piece this one screens
-- Working (work, enable): nearer the place, working the objective, damage on its target. A screen (screen, escort):
-- near the screened piece, hitting what threatens it. A hunt: damage on its figures. Reserve and unknown tasks: 0.
function S.steer(intent, option, set)
  set = set or S.DEFAULTS
  if type(intent)~='table' or type(option)~='table' then return 0 end
  local w = tonumber(intent.weight) or 0
  if w<=0 then return 0 end
  local task, kind = intent.task, option.type
  if task=='work' or task=='enable' or task=='hunt' then
    if kind=='place' then
      if type(option.spaces)~='number' then return 0 end
      if option.chase then return -w*set.steerChase*math.max(0, option.spaces) end
      if task=='hunt' then return 0 end
      local v = -w*set.steerMove*math.max(0, option.spaces)
      if option.hold and option.spaces<=0 and (intent.kind=='stand' or intent.block) then v = v+w*set.steerHold end
      return v
    elseif kind=='interact' then
      if option.target~=nil and option.target==intent.object and task~='hunt' then return w*set.steerWork end
    elseif kind=='attack' then
      local hit = option.target~=nil and (option.target==intent.object or has(intent.figures, option.target))
      if hit then return w*set.steerAttack*math.max(0, tonumber(option.ev) or 0) end
    end
  elseif task=='screen' or task=='escort' then
    if kind=='place' and type(option.spaces)=='number' then return -w*set.steerScreen*math.max(0, option.spaces-2) end
    if kind=='attack' and option.threatens then return w*set.steerGuard*math.min(1, math.max(0, tonumber(option.ev) or 1)) end
  end
  return 0
end

-- For the Imperial plan (S5, imperial-plan.lua), which adds objectives of its own to the Imperial situation:
-- S.rateIn(ctx, piece, objective, from, memo) is the adapter's rate on any situation read here (the Rebels' one the
-- Empire keeps as ctx.rebel included), worked in the named IAEval memo; S.spacesIn(ctx, objective, figure) the walking
-- spaces to an objective's place (every door open); S.gatedIn(ctx, objective) adds the door it waits behind.
function S.rateIn(ctx, p, o, from, memo) return privately(memo or ('plan-'..ctx.side), pieceRate, ctx, p, o, from) end
function S.spacesIn(ctx, o, f) return spacesTo(ctx, o, f) end
function S.gatedIn(ctx, o) return gated(ctx, o) end

-- S.focus(plan, option, settings) -> the term for an attack on the plan's focus, the figure a whole side's plan puts
-- first (S5: the Empire's priority target, the Rebels' runner): steerFocus for each point of damage expected on it,
-- for every piece of the side, whatever its own task. plan is a seat's copy (plan.focus a figure id).
function S.focus(plan, option, set)
  set = set or S.DEFAULTS
  if type(plan)~='table' or plan.focus==nil or type(option)~='table' or option.type~='attack' then return 0 end
  if option.target~=plan.focus then return 0 end
  return set.steerFocus*math.max(0, tonumber(option.ev) or 0)
end

-- The adapter ---------------------------------------------------------------------------------------------------------
local PUBLIC_FACT ={kind=true, by=true, target=true, round=true, amount=true, damage=true, figure=true, group=true,
  side=true, at=true, to=true, from=true, result=true, card=true, door=true, token=true, strain=true}

function S.adapter(side, settings, opts)
  assert(side=='rebel' or side=='imperial', 'a side')
  local set = settings or S.DEFAULTS
  local memoName = (opts and opts.memo) or ('plan-'..side)
  local a = {side=side}
  local last = {view=nil, ctx=nil}
  local facts = {}
  local function ctxOf(view)
    if last.view~=view or not last.ctx then
      last.ctx = privately(memoName, read, view, side, set)
      last.view = view
    end
    return last.ctx
  end
  a.pieces = function(view) return ctxOf(view).pieces end
  a.objectives = function(view) return ctxOf(view).objectives end
  a.features = function(view) return ctxOf(view).features end
  a.clock = function(view) local ctx = ctxOf(view) return {now=ctx.now, deadline=ctx.deadline} end
  a.rate = function(piece, o, sit, from)
    local ctx = last.ctx
    if not ctx or not piece or not o then return 0, 0, 0 end
    return privately(memoName, pieceRate, ctx, piece, o, from)
  end
  -- A screen takes a share of its target's risk by the screener's role, and stands where its target stands.
  a.cover = function(piece, task, sit)
    local ctx = last.ctx
    if not ctx or not task or task.task~='screen' then return 0, 0 end
    local target = sit and sit.piece and sit.piece[task.target]
    if not target then return 0, 0 end
    if target==piece then return 0, 1000 end -- nobody screens itself
    local roles = piece.roles or {}
    local share = 0.2
    if roles[1]=='tank' or roles[1]=='screen' then share = 0.5 elseif has(roles, 'tank') or has(roles, 'screen') then share = 0.4
    elseif has(roles, 'striker-melee') or has(roles, 'striker-ranged') then share = 0.3 end
    local tf = ctx.s.figures[target.figures[1]]
    local spot = {id='screen:'..target.id, place=T.squaresOf(tf)}
    local risk = 0
    privately(memoName, function()
      for _,fid in ipairs(piece.figures) do risk = risk+danger(ctx, ctx.s.figures[fid], spot) end
    end)
    ctx.dist[spot.id] = nil
    return share, risk
  end
  a.templates = function(sit) local ctx = last.ctx return ctx and ctx.templates or {} end
  -- The floor's intent term for one option (S.steer, below).
  a.steer = function(intent, option, score) return S.steer(intent, option, set) end
  a.observe = function(fact)
    if type(fact)~='table' or type(fact.kind)~='string' then return false end
    local copy = {}
    for k,v in pairs(fact) do
      if not PUBLIC_FACT[k] or type(v)=='table' then return false end
      copy[k] = v
    end
    facts[#facts+1] = copy
    if #facts>200 then table.remove(facts, 1) end
    return true
  end
  a.facts = function() local out = {} for i,f in ipairs(facts) do out[i] = f end return out end
  a.explain = function(plan, sit)
    local ctx = last.ctx
    if not ctx then return nil end
    local out = {}
    for i,u in ipairs(ctx.unknown) do out[i] = u end
    return {unknown=out}
  end
  a.read = function(view) return ctxOf(view) end
  return a
end

-- The Imperial planner's view --------------------------------------------------------------------------------------------
-- What the Imperial player may know, as copies: IAView.of(match, 'imperial') (its hidden part included), the board (all
-- public), the mission's endings with the hidden ones marked and whether each is revealed, its rules and which are
-- switched on, and the targets used so far. Never the Rebels' secret (match.secret.rebel) or plan.
function S.imperialView(m)
  local out = deep(V.of(m, 'imperial'))
  out.legal = nil
  out.state = V.redactState(m.s)
  local ms = m.tracker
  out.mission = {id=ms.mission.id, name=ms.mission.name}
  out.endings = {}
  for i,e in ipairs(ms.mission.endings or {}) do
    out.endings[i] = {id=e.id, winner=e.winner, text=e.text, when=deep(e.when), hidden=e.hidden==true,
      revealed=(ms.revealed or {})[e.id]==true}
  end
  out.rules = {}
  for i,r in ipairs(ms.mission.rules or {}) do out.rules[i] = deep(r) end
  out.ruleOn = deep(ms.rules or {})
  out.done, out.doneBy = deep(m.done or {}), deep(m.doneBy or {})
  out.round = m.s.round
  -- (S5) the places the Empire has secured so far (Under Siege's capture sites): public, the token is claimed in front
  -- of the table, and by the rules each counts once
  out.secured = {}
  for _,f in ipairs(m.facts or {}) do
    if f.on=='secured' and f.side=='imperial' and f.target~=nil then out.secured[f.target] = true end
  end
  return out
end

-- Imperial Assault reads of the other side (phase S6 of docs/strategy.md, section 5): the IA game half of the shared
-- opponent model (StrategyOpponent, tts/strategy/opponent.lua). Pure Lua 5.2 with no Tabletop Simulator calls and no
-- random numbers. Needs the tactics, IAEval, IAView, StrategyCore, StrategyOpponent, IARoles and IASituation loaded
-- first, and IARebelPlan for its board signature (strategy/files.json).
--
-- What it reads, from the public board alone: what the other side is going for (the objectives of that side's graph,
-- built by IASituation from the public view, that its figures walk towards or stand at), who leads on it (the runner),
-- and each of its figures' state (low health, strain near endurance, alone, already activated, and for a low hero the
-- chance it rests). The tendencies (src/tendencies.js) move those estimates by at most their bound.
--
-- Only public views are read. A Rebel seat's own view is stripped to its public part (no own, partners, team, secret,
-- hints or legal list); the Imperial view holds the games master's secrets, so it is refused, and the Empire's model
-- reads IAReads.publicView(match), the same public view every seat may know (secret face-down tokens by their neutral
-- names). The other side's graph is built in the reader's own IAEval memo ('reads-rebel', 'reads-imperial').
--
-- IAReads.DEFAULTS, IAReads.settings(t): the named weights below, merged and checked.
-- IAReads.public(view) -> a public copy of a view, or nil and why.
-- IAReads.publicView(match) -> the public view of an offline match (IAView.rebel with nobody's own, team or secret).
-- IAReads.game(side, settings) -> the game half for StrategyOpponent, for a seat of that side; each call makes its own.
-- IAReads.model(side, settings, opponentSettings) -> StrategyOpponent.new(IAReads.game(side, settings), side, ...).
-- IAReads.update(model, view) -> StrategyOpponent.update: the reads, or nil and why. The reads:
--   {side=, about=, round=, top=objective id or nil, runner=figure id or nil, objectiveFirst=estimate,
--    goingFor={{objective=, name=, kind=, weight= (0 to 1, the listed ones share 1), score=, by={figures, nearest first},
--      target= (the door, object or token; for a protect, the objective it guards; for wound-all or a hunt, the hero
--      they close on), frees=, enables=, needs=}, ...} best first,
--    figures={[id]={low=, wounded=, strained=, isolated=, acted=, rest=}} for the other side's figures}
-- IAReads.forPlanner(planner, view) -> the reads, keeping one model on an IARebelPlan planner (planner.opponent, made
--   for planner.side on first use). The light hook for S5 and S7: call it beside IARebelPlan.update with the public view.
-- The public facts it gives the tendencies (StrategyOpponent.facts), about the other side only, each {kind=, side=,
-- round=, figure=}: progress (an objective of theirs moved on), fight (none did, and the reader's figures were hit),
-- rest or press (a hero that was low this round recovered strain or damage, or did not; at the round's end), apart or
-- together (each of their figures, at the round's end).
IAReads = IAReads or {}
local R = IAReads
local T, E, V, O = IATactics, IAEval, IAView, StrategyOpponent
local key = T.key

R.GAME = 'imperial-assault'
R.TENDENCIES = {'objective', 'rests', 'splits'}
R.DEFAULTS = {
  near = 2,             -- spaces from an objective's place that count as working on it
  nearBonus = 3,        -- being that near, counted as spaces walked towards it
  window = 4,           -- snapshots back that a figure's walk is measured from
  apart = 3,            -- squares beyond which a figure has no friend
  low = 1/3,            -- health left, as a share, that counts as low
  rest = 0.5,           -- the base estimate that a low hero rests
  objectiveFirst = 0.5, -- the base estimate that the other side goes for its objectives before a fight
  top = 5,              -- objectives listed in goingFor at most
}
local WHOLE = {window=true, top=true}
function R.settings(t)
  local out = {}
  for k,v in pairs(R.DEFAULTS) do out[k] = v end
  for k,v in pairs(t or {}) do
    if R.DEFAULTS[k]==nil then return nil, 'unknown setting '..tostring(k) end
    if type(v)~='number' or v~=v or v<0 or v>1000 then return nil, k..' must be a number from 0 to 1000' end
    if WHOLE[k] and v~=math.floor(v) then return nil, k..' must be a whole number' end
    out[k] = v
  end
  if out.window<1 or out.top<1 then return nil, 'window and top must be at least 1' end
  return out
end

local function other(side) if side=='rebel' then return 'imperial' end return 'rebel' end
local function copy(v)
  if type(v)~='table' then return v end
  local out = {}
  for k,x in pairs(v) do out[k] = copy(x) end
  return out
end
local function sorted(t)
  local ks = {}
  for k in pairs(t or {}) do ks[#ks+1] = k end
  table.sort(ks, function(a, b) return tostring(a)<tostring(b) end)
  return ks
end

-- Public views --------------------------------------------------------------------------------------------------------
local function strip(view, fresh)
  if type(view)~='table' then return nil, 'not a public view' end
  if view.hidden~=nil then
    return nil, 'the Imperial view holds the games master\'s secrets; the opponent model reads only the public view (IAReads.publicView)'
  end
  if type(view.state)~='table' or view.state.redacted~=true then
    return nil, 'not a public view: it needs a redacted copy of the board (IAReads.publicView)'
  end
  local out = {public=true, redacted=true, round=view.round, threat=view.threat, threatLevel=view.threatLevel}
  out.state = fresh and view.state or V.redactState(view.state)
  out.mission = view.mission and {id=view.mission.id, name=view.mission.name} or nil
  out.endings = {}
  for _,e in ipairs(view.endings or {}) do
    if e.hidden~=true or e.revealed==true then
      out.endings[#out.endings+1] = {id=e.id, winner=e.winner, text=e.text, when=copy(e.when)}
    end
  end
  out.rules, out.ruleOn = {}, {}
  for _,r in ipairs(view.rules or {}) do
    local on = view.ruleOn==nil or view.ruleOn[r.id]==true
    if on then out.rules[#out.rules+1] = copy(r); out.ruleOn[r.id] = true end
  end
  out.revealed = {}
  for i,e in ipairs(view.revealed or {}) do out.revealed[i] = {id=e.id, text=e.text} end
  out.done, out.doneBy = copy(view.done or {}), copy(view.doneBy or {})
  out.objects, out.goals = copy(view.objects or {}), copy(view.goals or {})
  return out
end
function R.public(view) return strip(view, false) end

function R.publicView(m)
  local rv = V.rebel(m.s, m.tracker, {revealed=m.revealed, done=m.done, doneBy=m.doneBy, hidden=m.hidden, legal={}})
  return strip(rv, true)
end

-- Walking, with every door open (doors are steps of their own, as in IASituation) --------------------------------------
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
local function spacesFrom(dist, squares)
  local best = nil
  for _,sq in ipairs(squares or {}) do
    local v = dist[key(sq[1], sq[2])]
    if v and (not best or v<best) then best = v end
  end
  return best
end
local function cheb(a, b)
  local best = nil
  for _,p in ipairs(a) do for _,q in ipairs(b) do
    local d = math.max(math.abs(p[1]-q[1]), math.abs(p[2]-q[2]))
    if not best or d<best then best = d end
  end end
  return best or math.huge
end

-- The game half ---------------------------------------------------------------------------------------------------------
local MOVING = {hunt=true, ['wound-all']=true}

function R.game(side, settings)
  assert(side=='rebel' or side=='imperial', 'a side')
  local set = settings and assert(R.settings(settings)) or assert(R.settings())
  local about = other(side)
  -- all of this is the reader's own: one per model, never shared between sides
  local adapter = IASituation.adapter(about, nil, {memo='reads-'..side})
  local cache = {sig=nil, objectives={}, dist={}, targets={}, prep=nil}
  local lowAt = {}
  local g = {id=R.GAME, tendencies=copy(R.TENDENCIES), side=side, about=about}

  -- The other side's objective graph from the public view, as compact plain data, rebuilt when the board's
  -- objective-bearing parts change (IARebelPlan's signature).
  local function graph(pub)
    local sig = IARebelPlan and IARebelPlan.signature and IARebelPlan.signature(pub) or nil
    if sig and sig==cache.sig then return cache.objectives end
    local ctx = adapter.read(pub)
    local out, targets = {}, {}
    for _,o in ipairs(ctx.objectives or {}) do
      if o.kind~='hold' and o.kind~='all' then
        local enables = nil
        for _,en in ipairs(o.enables or {}) do enables = enables or {}; enables[#enables+1] = en.objective end
        out[#out+1] = {id=o.id, kind=o.kind, name=o.name, target=o.target, of=o.of, place=copy(o.place),
          needs=copy(o.needs), enables=enables, frees=copy(o.frees), figures=copy(o.figures),
          progress=o.progress or 0, impossible=o.impossible==true}
        if o.target~=nil and (o.kind=='destroy' or o.kind=='open' or o.kind=='interact') then targets[o.target] = true end
      end
    end
    local doors = {}
    for id in pairs(pub.state.doors or {}) do doors[id] = {open=true} end
    cache.sig, cache.objectives, cache.targets, cache.dist = sig, out, targets, {}
    cache.prep = T.prepared({map=pub.state.map, doors=doors}).move
    return out
  end

  -- Where an objective is now: a hunt or wound-all follows its figures; the rest stay put.
  local function placeOf(o, s)
    if not MOVING[o.kind] then return o.place end
    local out = {}
    local ids = o.figures
    if o.kind=='wound-all' then
      ids = {}
      for _,fid in ipairs(s.order or {}) do
        local f = s.figures[fid]
        if f and f.alive and f.side=='rebel' and T.isHero(f) then ids[#ids+1] = fid end
      end
    end
    for _,fid in ipairs(ids or {}) do
      local f = s.figures[fid]
      if f and f.alive then for _,sq in ipairs(T.squaresOf(f)) do out[#out+1] = sq end end
    end
    return out
  end
  local function distOf(o, s)
    if not MOVING[o.kind] then
      local d = cache.dist[o.id]
      if not d then d = spread(cache.prep, s.map, o.place or {}); cache.dist[o.id] = d end
      return d
    end
    return spread(cache.prep, s.map, placeOf(o, s))
  end

  local function theirs(s)
    local out = {}
    for _,fid in ipairs(s.order or {}) do
      local f = s.figures[fid]
      if f and f.alive and f.side==about and not E.isObject(f) then out[#out+1] = fid end
    end
    return out
  end
  local function groupOf(s)
    local out = {}
    for gid,gr in pairs(s.groups or {}) do for _,fid in ipairs(gr.figures or {}) do out[fid] = gid end end
    return out
  end

  function g.public(view) return strip(view, false) end

  function g.snapshot(model, pub)
    local s = pub.state
    local snap = {round=pub.round or s.round, figures={}, doneBy={}, objects={}, doors={}}
    local groups = groupOf(s)
    for _,fid in ipairs(s.order or {}) do
      local f = s.figures[fid]
      if f and not E.isObject(f) then
        local held = 0
        for _ in pairs(f.carrying or {}) do held = held+1 end
        snap.figures[fid] = {side=f.side, alive=f.alive==true, hero=T.isHero(f), group=groups[fid], squares=T.squaresOf(f),
          damage=f.damage or 0, strain=f.strain or 0, health=T.stat(f, 'health'), wounded=f.wounded==true, held=held}
      end
    end
    for k in pairs(pub.doneBy or {}) do snap.doneBy[k] = true end
    for _,oid in ipairs(s.objectOrder or {}) do
      local o = s.objects[oid]
      snap.objects[oid] = {alive=o.alive==true, damage=o.damage or 0}
    end
    for id,d in pairs(s.doors or {}) do snap.doors[id] = d.open==true end
    return snap
  end

  function g.read(model, pub)
    local s = pub.state
    local objectives = graph(pub)
    local base = model.history[math.max(1, #model.history-set.window+1)]
    local live = {}
    for _,o in ipairs(objectives) do
      if o.progress<1 and not o.impossible then
        local place = placeOf(o, s)
        if place and #place>0 then live[#live+1] = o end
      end
    end
    local dists = {}
    for i,o in ipairs(live) do dists[i] = distOf(o, s) end
    local score, by, credit = {}, {}, {}
    for _,fid in ipairs(theirs(s)) do
      local f = s.figures[fid]
      local now = T.squaresOf(f)
      local was = base and base.figures[fid] and base.figures[fid].alive and base.figures[fid].squares or nil
      local best, bestI, bestNow = 0, nil, nil
      for i,o in ipairs(live) do
        local dNow = spacesFrom(dists[i], now)
        if dNow then
          local sc = 0
          if was then
            local dWas = MOVING[o.kind] and spacesFrom(spread(cache.prep, s.map, placeOf(o, s)), was) or spacesFrom(dists[i], was)
            if dWas and dWas>dNow then sc = dWas-dNow end
          end
          if dNow<=set.near then sc = sc+set.nearBonus end
          if sc>best or (sc==best and sc>0 and bestNow and dNow<bestNow) then best, bestI, bestNow = sc, i, dNow end
        end
      end
      if bestI then
        local o = live[bestI]
        score[o.id] = (score[o.id] or 0)+best
        by[o.id] = by[o.id] or {}
        by[o.id][#by[o.id]+1] = {id=fid, d=bestNow}
        if MOVING[o.kind] then
          -- the hero this figure closes on: the nearest of the objective's figures
          local near, nd = nil, math.huge
          local ids = o.figures
          if o.kind=='wound-all' then ids = {} for _,h in ipairs(s.order) do local hf = s.figures[h] if hf.alive and hf.side=='rebel' and T.isHero(hf) then ids[#ids+1] = h end end end
          for _,h in ipairs(ids or {}) do
            local hf = s.figures[h]
            if hf and hf.alive then
              local d = cheb(now, T.squaresOf(hf))
              if d<nd then near, nd = h, d end
            end
          end
          if near then credit[o.id] = credit[o.id] or {}; credit[o.id][near] = (credit[o.id][near] or 0)+best end
        end
      end
    end
    local list = {}
    for i,o in ipairs(live) do
      if (score[o.id] or 0)>0 then
        local who = by[o.id]
        table.sort(who, function(a, b) if a.d~=b.d then return a.d<b.d end return a.id<b.id end)
        local ids = {}
        for j,w in ipairs(who) do ids[j] = w.id end
        local target = o.target
        if o.kind=='protect' then target = o.of end
        if credit[o.id] then
          local bestH, bestC = nil, -1
          for _,h in ipairs(sorted(credit[o.id])) do if credit[o.id][h]>bestC then bestH, bestC = h, credit[o.id][h] end end
          target = bestH
        end
        list[#list+1] = {objective=o.id, name=o.name, kind=o.kind, score=score[o.id], by=ids, target=target,
          frees=copy(o.frees), enables=copy(o.enables), needs=copy(o.needs), order=i}
      end
    end
    table.sort(list, function(a, b) if a.score~=b.score then return a.score>b.score end return a.order<b.order end)
    while #list>set.top do table.remove(list) end
    local total = 0
    for _,e in ipairs(list) do total = total+e.score end
    for _,e in ipairs(list) do e.weight = e.score/total; e.order = nil end
    -- each of their figures, as anyone at the table sees it
    local figures = {}
    local groups = groupOf(s)
    local mine = theirs(s)
    for _,fid in ipairs(mine) do
      local f = s.figures[fid]
      local health = T.stat(f, 'health')
      local left = health-(f.damage or 0)
      local hero = T.isHero(f)
      local alone = true
      for _,oid in ipairs(mine) do
        if oid~=fid and groups[oid]~=groups[fid] and cheb(T.squaresOf(f), T.squaresOf(s.figures[oid]))<=set.apart then alone = false end
      end
      local gr = groups[fid] and s.groups[groups[fid]]
      local read = {low=health>0 and left<=set.low*health, wounded=f.wounded==true, isolated=alone,
        acted=gr~=nil and (gr.used or 0)>=(gr.activations or 1),
        strained=hero and (f.strain or 0)>=T.stat(f, 'endurance')-1 or false}
      if hero and read.low then read.rest = O.adjust(model, 'rests', set.rest) end
      figures[fid] = read
    end
    return {side=side, about=about, round=pub.round or s.round, goingFor=list, top=list[1] and list[1].objective or nil,
      runner=list[1] and list[1].by[1] or nil, figures=figures, objectiveFirst=O.adjust(model, 'objective', set.objectiveFirst)}
  end

  -- Public facts for the tendencies, from the last snapshot and this one.
  function g.facts(model, before, now, pub)
    local out = {}
    local function fact(kind, round, figure) out[#out+1] = {kind=kind, side=about, round=round, figure=figure} end
    local order = pub.state.order or {}
    if before then
      local progress = false
      for _,k in ipairs(sorted(now.doneBy)) do
        if not before.doneBy[k] then
          local fid = k:match('^(.-)|')
          local f = fid and now.figures[fid]
          if f and f.side==about then progress = true end
        end
      end
      for oid,o in pairs(now.objects) do
        local b = before.objects[oid]
        if b and b.alive and cache.targets[oid] and (o.damage>b.damage or not o.alive) then progress = true end
      end
      for id,open in pairs(now.doors) do if open and before.doors[id]==false and cache.targets[id] then progress = true end end
      for fid,f in pairs(now.figures) do
        local b = before.figures[fid]
        if b and f.side==about and f.held>b.held then progress = true end
      end
      local hit = false
      for fid,f in pairs(now.figures) do
        local b = before.figures[fid]
        if b and f.side==side and b.alive and (f.damage>b.damage or not f.alive or (f.wounded and not b.wounded)) then hit = true end
      end
      if progress then fact('progress', now.round) elseif hit then fact('fight', now.round) end
      -- the round's end: did each low hero rest, and who stood apart
      if (now.round or 0)>(before.round or 0) then
        for _,fid in ipairs(order) do
          local was = lowAt[fid]
          local f = now.figures[fid]
          if was and f and f.alive then
            if f.strain<was.strain or f.damage<was.damage then fact('rest', before.round, fid) else fact('press', before.round, fid) end
          end
        end
        lowAt = {}
        local reads = model.reads and model.reads.figures or {}
        for _,fid in ipairs(order) do
          local r = reads[fid]
          if r then fact(r.isolated and 'apart' or 'together', before.round, fid) end
        end
      end
    end
    -- heroes of theirs that are low now: remembered with their strain and damage until the round ends
    for _,fid in ipairs(order) do
      local f = now.figures[fid]
      if f and f.alive and f.side==about and f.hero and f.health>0 and (f.health-f.damage)<=set.low*f.health and not lowAt[fid] then
        lowAt[fid] = {strain=f.strain, damage=f.damage}
      end
    end
    return out
  end
  return g
end

function R.model(side, settings, opponentSettings) return O.new(R.game(side, settings), side, opponentSettings) end
function R.update(model, view) return O.update(model, view) end

function R.forPlanner(planner, view)
  if type(planner)~='table' then return nil, 'no planner' end
  planner.opponent = planner.opponent or R.model(planner.side)
  return R.update(planner.opponent, view)
end

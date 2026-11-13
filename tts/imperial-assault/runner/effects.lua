-- Imperial Assault mission runner: every effect of missions/FORMAT.md carried out on the tactics state, and the
-- figures an effect names (its target, figure or who: an id, a unit, a side, or a phrase such as 'each hero within 3
-- spaces of the opened door'). Load after runner/runner.lua.
local R = IARunner
local T = IATactics
local EFFECTS = R.EFFECTS
local xy, listHas = R.xy, R.listHas
local function key(x, y) return x..','..y end

-- Which figures an effect names ------------------------------------------------------------------------------------------
local function alive(r, fid) local f = fid and r.s.figures[fid]; return f and f.alive and not f.object end
local function unitByName(word)
  local w = word:lower():gsub('s$', '')
  for id,u in pairs(T.UNITS) do
    local n = (u.name or ''):lower()
    if n==w or n==word:lower() or id:lower()==w then return id end
  end
  return nil
end
-- The centre a "within n spaces of" counts from: the effect's of, near or from, or what the phrase names.
local function centreOf(r, e, ctx, phrase)
  local fact = (ctx and ctx.fact) or {}
  local c = e.of or e.near or e.from
  if c then return c end
  if phrase then
    if phrase:find('door') then return fact.door or ctx.door end
    if phrase:find('chos') then return ctx.chosen or ctx.square end
  end
  return ctx.centre or fact.door or fact.target or fact.figure
end
local function within(r, ids, n, centre)
  if not n or not centre then return ids end
  local out = {}
  local cfid = R.figureOf(r, centre)
  for _,id in ipairs(ids) do
    local d = nil
    if cfid and cfid==id then d = 0 else d = R.distanceTo(r, id, centre) end
    if d and d<=n then out[#out+1] = id end
  end
  return out
end
-- R.targets(r, spec, e, ctx) -> list of figure ids, and true when the phrase means one of them, chosen by a player.
function R.targets(r, spec, e, ctx)
  ctx = ctx or {}
  e = e or {}
  local s = r.s
  local fact = ctx.fact or {}
  if spec==nil then spec = ctx.subject or ctx.chosen or fact.figure end
  if spec==nil then return {} end
  if type(spec)=='table' then
    local out = {}
    for _,x in ipairs(spec) do for _,id in ipairs((R.targets(r, x, e, ctx))) do out[#out+1] = id end end
    return out
  end
  local ids, one = {}, false
  local fid = R.figureOf(r, spec)
  if fid and s.figures[fid] then ids = {fid}
  elseif s.groups[spec] then for _,id in ipairs(s.groups[spec].figures) do ids[#ids+1] = id end
  elseif T.UNITS[spec] or R.missionFigure(r, spec) then ids = R.figuresNamed(r, spec); r.lastKnown = true
  else
    local text = spec:lower()
    local n, rest = text:match('within (%d+) spaces? of (.+)$')
    local core = text:gsub(' within .*$', '')
    if core=='attacker' or core=='self' then ids = {fact.figure}
    elseif core=='that hero' or core=='that figure' or core=='target' then ids = {ctx.subject or fact.hero or fact.figure}
    elseif core=='active-hero' then
      local a = s.active and s.active.figure
      ids = {(a and s.figures[a] and T.isHero(s.figures[a]) and a) or fact.hero}
    elseif core:find('chosen') then ids = {ctx.chosen}
    elseif core=='revealed-trooper' then ids = {r.replaced[fact.token or '']}
    elseif core=='rebel' or core=='imperial' then
      ids = R.living(r, core)
      one = e.kind=='interrupt'
    elseif core=='hero' or core=='heroes' then ids = R.figuresNamed(r, 'hero'); one = e.kind=='heal' and not e.within
    elseif core:find('carrying') then
      local what = core:match('carrying an? (%a+)')
      for _,id in ipairs(R.figuresNamed(r, core:find('hero') and 'hero' or 'any')) do
        for tid in pairs(s.figures[id].carrying or {}) do
          local t = s.tokens[tid]
          if t and (t.kind==what or tid:find(what or '', 1, true)) then ids[#ids+1] = id break end
        end
      end
    else
      local quant, side, word = core:match('^(%a+) (%a+) (%a+)')
      local q = core:match('^(%a+)')
      if q=='one' or q=='an' or q=='a' or q=='any' then one = true end
      local sideWord = core:match('(rebel)') or core:match('(imperial)')
      if core:find('other hero') or core:find('hero') then
        ids = R.figuresNamed(r, 'hero')
        if core:find('other') then
          local me = R.figureOf(r, e.near or e.from or '') or fact.figure
          local keepList = {}
          for _,id in ipairs(ids) do if id~=me then keepList[#keepList+1] = id end end
          ids = keepList
        end
      elseif core:find('figure') then
        ids = R.living(r, sideWord)
      else
        local name = core:gsub('^each ', ''):gsub('^every ', ''):gsub('^one ', ''):gsub('^any ', '')
        local unit = unitByName(name)
        if unit then ids = R.figuresNamed(r, unit) end
      end
      if not core:find('^each') and not core:find('^every') and not one and sideWord and #ids>1 and e.kind=='interrupt' then one = true end
    end
    if n then ids = within(r, ids, tonumber(n), centreOf(r, e, ctx, rest)) end
  end
  if e.within and not (type(spec)=='string' and spec:find('within')) then ids = within(r, ids, e.within, centreOf(r, e, ctx)) end
  local out = {}
  for _,id in ipairs(ids) do if alive(r, id) then out[#out+1] = id end end
  return out, one
end

-- Carry an effect out on each figure it names; when it names one of several, the side the effect belongs to picks.
local function eachTarget(r, e, ctx, spec, fn, by)
  r.lastKnown = false
  local ids, one = R.targets(r, spec, e, ctx)
  if #ids==0 then
    -- nobody it names is on the map: nothing happens (a phrase the runner could not read is counted)
    if not r.lastKnown and not (type(spec)=='string' and R.figureOf(r, spec)) then r.stats.unresolved[e.kind] = (r.stats.unresolved[e.kind] or 0)+1 end
    return
  end
  if one and #ids>1 then
    local options = {}
    for _,id in ipairs(ids) do options[#options+1] = {id=id, text=r.s.figures[id].unit.name..' ('..id..')'} end
    R.queue(r, {by=by or e.by or 'imperial', kind='choose', ask={kind='choose', effect={text=e.text or 'Which figure?', options=options}},
      pick=function(rr, id) fn(id) end})
    return
  end
  if one then ids = {ids[1]} end
  for _,id in ipairs(ids) do fn(id) end
end
R.eachTarget = eachTarget

-- Tracker-only effects: the tracker keeps them; nothing changes on the table --------------------------------------------
local function none() end
for _,k in ipairs({'setCounter', 'addCounter', 'setFlag', 'trigger', 'endMission', 'revealEnding', 'choose', 'enableRule', 'disableRule'}) do
  EFFECTS[k] = none
end
-- The campaign's effects go to the result.
for k in pairs(R.CAMPAIGN) do EFFECTS[k] = function(r, e) if not r.over then r.rewards[#r.rewards+1] = e end end end
EFFECTS.instruction = function(r, e) R.say(r, e.text, {instruction=true}) end

-- Tokens ---------------------------------------------------------------------------------------------------------------
EFFECTS.revealToken = function(r, e, ctx)
  local t = r.s.tokens[e.token]
  local h = r.hidden[e.token]
  if h then if t then t.kind = h.kind or t.kind; t.colour = h.colour or t.colour end; r.hidden[e.token] = nil end
  R.emit(r, {kind='tokenRevealed', token=e.token, tokenKind=t and t.kind, colour=t and t.colour})
end
EFFECTS.flipTokens = function(r, e)
  for tid,tt in pairs(r.tracker.tokens) do
    local t = r.s.tokens[tid]
    if t and t.side~=tt.side then t.side = tt.side; R.emit(r, {kind='tokenFlipped', token=tid, side=tt.side}) end
  end
end
EFFECTS.removeToken = function(r, e)
  local t = r.s.tokens[e.token]
  if t then t.active = false end
  if r.objects[e.token] then R.removeObject(r, e.token) end
  R.emit(r, {kind='tokenRemoved', token=e.token})
end
EFFECTS.placeToken = function(r, e)
  local s = r.s
  local at = e.at or (r.tracker.tokens[e.token] and r.tracker.tokens[e.token].at)
  local x, y = xy(at)
  if not x then return end
  local t = s.tokens[e.token]
  if not t then
    local mt = nil
    for _,tok in ipairs(r.mission.tokens or {}) do if tok.id==e.token then mt = tok end end
    t = {id=e.token, kind=(mt and mt.kind) or 'token', colour=mt and mt.colour, side=mt and mt.side}
    s.tokens[e.token] = t; s.tokenOrder[#s.tokenOrder+1] = e.token
  end
  t.x, t.y, t.active = x, y, true
  R.emit(r, {kind='tokenPlaced', token=e.token, at=key(x, y)})
end
-- A token replaced by a mission figure, on its square (or the nearest free one).
EFFECTS.replaceToken = function(r, e, ctx)
  local s = r.s
  local t = s.tokens[e.token]
  local mf = R.missionFigure(r, e.with)
  if not t or not mf then r.stats.unresolved.replaceToken = (r.stats.unresolved.replaceToken or 0)+1; return end
  t.active = false
  R.emit(r, {kind='tokenRemoved', token=e.token, why='replaced'})
  local at = R.freeSquareNear(r, t.x, t.y)
  if at then
    local side = (r.allies[mf.id] or r.allies[mf.unit or '']) and 'rebel' or nil
    R.placeMissionFigure(r, mf, at, side and {side=side} or nil)
    r.replaced[e.token] = mf.id
  end
end
-- The free square nearest (x, y) a small figure can stand on, as 'x,y'.
function R.freeSquareNear(r, x, y, w, h)
  local s = r.s
  local occ = T.occupancy(s)
  local best, bestD = nil, nil
  for k,sq in pairs(s.map.squares) do
    if not occ[k] and sq.terrain~='blocking' and sq.terrain~='impassable' then
      local d = math.max(math.abs(sq.x-x), math.abs(sq.y-y))
      if bestD==nil or d<bestD or (d==bestD and (sq.y<best.y or (sq.y==best.y and sq.x<best.x))) then best, bestD = sq, d end
    end
  end
  return best and key(best.x, best.y) or nil
end

-- Points, doors, objects -------------------------------------------------------------------------------------------------
EFFECTS.activatePoint = function(r, e) r.activePoints[e.point] = true end
EFFECTS.deactivatePoint = function(r, e) r.activePoints[e.point] = false end
local function openDoor(r, id, cause)
  local s = r.s
  if not s.doors[id] then return end
  R.unlockDoor(r, id)
  if not s.doors[id].open then
    s.doors[id].open = true
    s.log[#s.log+1] = {event='doorOpened', door=id, round=s.round, cause=cause or 'mission'}
  end
end
local function closeDoor(r, id, e)
  local s = r.s
  if not s.doors[id] or r.removedDoors[id] then return end
  local destroyed = r.destroyedDoors[id]
  if destroyed and not e.restore then return end
  r.destroyedDoors[id] = nil
  if e.locked then R.lockDoor(r, id, e.locked==true and 'all' or e.locked) end
  if s.doors[id].open then
    -- a figure in the doorway does not stop it; the door is an edge between squares
    r.quietOpen[id] = nil
    if T.closeDoor then T.closeDoor(s, id) -- logged doorClosed: the table hears it, the tracker gets the fact
    else
      s.doors[id].open = false
      R.emit(r, {kind='doorClosed', door=id})
      R.hook(r, 'doorClosed', id)
      R.report(r, {on='doorClosed', door=id})
    end
  else
    R.hook(r, 'doorClosed', id)
  end
end
-- Doors next to a figure or token (door={near=id}).
local function doorsNear(r, target)
  local out = {}
  local fid = R.figureOf(r, target)
  local f = fid and r.s.figures[fid]
  for id,door in pairs(r.s.map.doors) do
    if not r.s.doors[id].open and not r.removedDoors[id] then
      local near = false
      if f then near = R.besideDoor(r, f, id)
      else
        for k in pairs(door.squares) do
          local x, y = T.parsePos(k)
          for _,sq in ipairs(R.squaresOf(r, target)) do if math.max(math.abs(sq[1]-x), math.abs(sq[2]-y))<=1 then near = true end end
        end
      end
      if near then out[#out+1] = id end
    end
  end
  table.sort(out)
  return out
end
EFFECTS.openDoor = function(r, e, ctx)
  if type(e.door)~='table' then openDoor(r, e.door) return end
  local list = doorsNear(r, e.door.near)
  if #list==0 then return end
  if #list==1 then openDoor(r, list[1]) return end
  local options = {}
  for _,id in ipairs(list) do options[#options+1] = {id=id, text='Open '..id} end
  R.queue(r, {by=e.by or (ctx and ctx.fact and ctx.fact.side) or 'rebel', kind='choose', ask={kind='choose', effect={text='Which door opens?', options=options}},
    pick=function(rr, id) openDoor(rr, id) end})
end
-- secure: objectives next to a figure (or every one the target names) secured at once.
EFFECTS.secure = function(r, e, ctx)
  local s = r.s
  local fid = e.near and R.figureOf(r, e.near)
  local f = fid and s.figures[fid]
  for tid,t in pairs(s.tokens) do
    if t.active~=false and R.tokenMatches(r, e.target, tid) and (not e.near or (f and R.near(f, {{t.x, t.y}})) or (not f and R.near({x=t.x, y=t.y, w=1, h=1}, R.squaresOf(r, e.near)))) then
      r.pendingFacts[#r.pendingFacts+1] = {on='secured', target=tid, kind=t.kind, colour=t.colour, side=e.side or (ctx and ctx.fact and ctx.fact.side) or 'rebel', round=s.round}
    end
  end
  R.flushFacts(r)
end
EFFECTS.openAllDoors = function(r, e) for _,id in ipairs(R.doorsNamed(r, 'all')) do if not r.removedDoors[id] then openDoor(r, id) end end end
EFFECTS.closeDoor = function(r, e) closeDoor(r, e.door, e) end
EFFECTS.closeAllDoors = function(r, e) for _,id in ipairs(R.doorsNamed(r, 'all')) do closeDoor(r, id, e) end end
EFFECTS.lockDoor = function(r, e) for _,id in ipairs(R.doorsNamed(r, e.door)) do R.lockDoor(r, id, e.to or 'all') end end
EFFECTS.unlockDoor = function(r, e) for _,id in ipairs(R.doorsNamed(r, e.door)) do R.unlockDoor(r, id) end end
EFFECTS.removeDoor = function(r, e)
  openDoor(r, e.door, 'removed')
  r.removedDoors[e.door] = true
  for id,o in pairs(r.objects) do if o.door==e.door then R.removeObject(r, id) end end
  R.emit(r, {kind='doorRemoved', door=e.door})
end
EFFECTS.setHealth = function(r, e)
  local h = R.amount(r, e.health)
  for id,o in pairs(r.objects) do
    local so = r.s.objects[id]
    if so and (o.kind==e.target or id==e.target or o.door==e.target) then so.unit.health = h; if so.damage>=h then so.damage = h-1 end end
  end
end
EFFECTS.attackable = function(r, e)
  local targets = {}
  for _,obj in ipairs(r.mission.map.objects or {}) do
    if obj.id==e.target or obj.kind==e.target then targets[#targets+1] = {id=obj.id, kind=obj.kind, at=obj.at, door=obj.kind=='door' and obj.id or nil} end
  end
  if #targets==0 and r.s.map.doors[e.target] then targets[1] = {id=e.target, kind='door', door=e.target} end
  for _,obj in ipairs(targets) do R.addAttackable(r, obj, {id='effect:'..tostring(e.target), health=e.health, defence=e.defence, block=e.block, by=e.by}) end
end

-- Threat ---------------------------------------------------------------------------------------------------------------
EFFECTS.threat = function(r, e, ctx)
  local s = r.s
  local a = R.amount(r, e.amount, ctx) or 0
  local before = s.threat or 0
  s.threat = math.max(0, math.min(20, before+a))
  if a<0 then r.stats.threatSpent = r.stats.threatSpent+before-s.threat end
end
EFFECTS.stopThreatGain = function(r, e)
  if r.s.threatLevel~=0 then r.threatLevelWas = r.s.threatLevel end
  r.s.threatLevel = 0
end

-- Deploying --------------------------------------------------------------------------------------------------------------
-- Put a group (or a mission figure) on the map: where says {point=} or {at={x,y}}. A deployed reserved group leaves the
-- reserve; its card joins the Empire's (back in the hand once the group is defeated).
local function deployNow(r, e, where)
  local s = r.s
  local mf = e.figure and R.missionFigure(r, e.figure)
  local unit = e.group or e.unit or (mf and mf.unit)
  if mf and not mf.unit and not e.group then
    local at = where.at and key(where.at[1], where.at[2]) or (where.point and T.point(s, where.point) and key(T.point(s, where.point).x, T.point(s, where.point).y))
    if at then at = R.freeSquareNear(r, xy(at)) end
    if at then R.placeMissionFigure(r, mf, at) end
    return
  end
  if not unit or not T.UNITS[unit] then r.stats.unresolved.deploy = (r.stats.unresolved.deploy or 0)+1; return end
  local u = T.UNITS[unit]
  local side = e.side or (mf and mf.side~='neutral' and mf.side) or u.side or 'imperial'
  if r.allies[e.figure or ''] or r.allies[unit] then side = 'rebel' end
  local gid = (mf and not e.group and not s.groups[mf.id]) and mf.id or R.newGroupId(r, unit)
  local ids = {}
  for i=1,(u.figures or 1) do ids[i] = gid..'-'..i end
  if mf then ids[1] = mf.id end
  if mf and not e.group then ids = {mf.id} end
  local g, why = T.deploy(s, {id=gid, unit=unit, side=side, point=where.point, at=where.at, figures=ids})
  if not g then
    r.stats.refused = r.stats.refused+1
    R.say(r, 'The '..(u.name or unit)..' could not deploy: '..tostring(why)..'.')
    return
  end
  for i,x in ipairs(r.reserve) do if x==unit then table.remove(r.reserve, i) break end end
  if side=='imperial' and not mf then r.cards[gid] = {unit=unit, group=gid}; r.cardOrder[#r.cardOrder+1] = gid; r.groupCard[gid] = gid end
  if mf then
    r.named[mf.id] = mf.id; r.figureOfNamed[mf.id] = mf.id
    R.modFigure(r, s.figures[mf.id], mf)
  end
  for _,fid in ipairs(g.figures) do
    local f = s.figures[fid]
    if e.focused and not f.immune then f.conditions.focused = true end
    if e.damage then f.damage = math.min(T.stat(f, 'health')-1, f.damage+(R.amount(r, e.damage) or 0)) end
    if r.pendingMods[fid] then R.modFigure(r, f, {mods=r.pendingMods[fid]}); r.pendingMods[fid] = nil end
  end
  if e.exhausted then g.used = g.activations end
  -- each=true with points: one figure at each point
  if e.to and e.to.each and e.to.points then
    for i,fid in ipairs(g.figures) do
      local p = T.point(s, e.to.points[i] or '')
      if i>1 and p then
        local at = R.freeSquareNear(r, p.x, p.y)
        if at then local x, y = xy(at); T.place(s, fid, x, y) end
      end
    end
  end
end
R.deployNow = deployNow
-- Squares within n spaces of a target (counted as the engine counts), empty, and in the interior if asked.
local function squaresNear(r, target, n, interior)
  local s = r.s
  local occ = T.occupancy(s)
  local base = R.squaresOf(r, target)
  local inside = nil
  if interior then inside = {}; for _,at in ipairs(r.grid.interior or {}) do inside[at] = true end end
  local out = {}
  for k,sq in pairs(s.map.squares) do
    if not occ[k] and sq.terrain~='blocking' and sq.terrain~='impassable' and (not inside or next(inside)==nil or inside[k]) then
      for _,b in ipairs(base) do
        if math.max(math.abs(sq.x-b[1]), math.abs(sq.y-b[2]))<=n then out[#out+1] = k break end
      end
    end
  end
  table.sort(out)
  return out
end
EFFECTS.deploy = function(r, e, ctx)
  local s = r.s
  local to = e.to or {}
  local unit = e.group or e.unit or e.figure
  local function ask(squares, area)
    if #squares==0 then r.stats.refused = r.stats.refused+1; return end
    R.queue(r, {by=to.choice or 'imperial', kind='deployArea', ask={kind='deployArea', squares=squares, unit=unit, area=area},
      deploy=function(rr, where) deployNow(rr, e, where) end})
  end
  if e.squares then
    local mx, my = nil, nil
    for _,at in ipairs(e.squares) do local x, y = xy(at); if not mx or y<my or (y==my and x<mx) then mx, my = x, y end end
    deployNow(r, e, {at={mx, my}})
  elseif to.point then deployNow(r, e, {point=to.point})
  elseif to.points and to.each then deployNow(r, e, {point=to.points[1]})
  elseif to.points then
    local live = {}
    for _,id in ipairs(to.points) do if r.activePoints[id]~=false then live[#live+1] = id end end
    if #live==0 then live = to.points end
    R.queue(r, {by=to.choice or 'imperial', kind='deployPoint', ask={kind='deployPoint', points=live, unit=unit},
      deploy=function(rr, where) deployNow(rr, e, where) end})
  elseif to.area then
    local squares = {}
    local occ = T.occupancy(s)
    for _,at in ipairs(IAMission.squaresFor(r.mission, to, r.grid)) do
      local sq = s.map.squares[at]
      if sq and not occ[at] and sq.terrain~='blocking' and sq.terrain~='impassable' then squares[#squares+1] = at end
    end
    ask(squares, to.area)
  elseif to.entrance then
    for _,q in ipairs(r.grid.points or {}) do if q.kind=='entrance' then local x, y = xy(q.at); deployNow(r, e, {at={x, y}}) return end end
  elseif to.anywhere then ask(R.emptySquares(r))
  elseif to.near then
    local target = to.near
    if type(target)=='table' and target.fact then target = ctx.fact and ctx.fact[target.fact] end
    ask(squaresNear(r, target, to.within or 1, to.interior))
  else
    r.stats.unresolved.deploy = (r.stats.unresolved.deploy or 0)+1
  end
end
EFFECTS.optionalDeployment = function(r, e) R.optionalDeployment(r, e) end

-- Figures: damage, healing, conditions, actions, moving, placing, changing side, numbers -----------------------------------
EFFECTS.damage = function(r, e, ctx)
  local n = R.amount(r, e.amount, ctx) or 0
  if n<=0 then return end
  eachTarget(r, e, ctx, e.target or e.figure, function(fid)
    local f = r.s.figures[fid]
    if f and f.alive then T.harm(r.s, f, n, 'mission') end
  end)
end
EFFECTS.heal = function(r, e, ctx)
  local n = R.amount(r, e.amount, ctx) or 0
  eachTarget(r, e, ctx, e.target or e.figure, function(fid)
    local f = r.s.figures[fid]
    if not f then return end
    f.damage = math.max(0, f.damage-n)
    if e.strain then f.strain = math.max(0, f.strain-(R.amount(r, e.strain) or 0)) end
    R.emit(r, {kind='healed', figure=fid, amount=n, damage=f.damage})
  end, 'rebel')
end
EFFECTS.condition = function(r, e, ctx)
  if e.targetIs and R.figureOf(r, e.targetIs)~=ctx.chosen then return end
  eachTarget(r, e, ctx, e.target or e.figure or (e.targetIs and ctx.chosen), function(fid)
    local f = r.s.figures[fid]
    if f and T.CONDITIONS[e.condition] and not f.immune then f.conditions[e.condition] = true; R.emit(r, {kind='condition', figure=fid, condition=e.condition}) end
  end)
end
-- interrupt: a figure acts out of turn (an order: move with its speed, attack, or move then attack).
EFFECTS.interrupt = function(r, e, ctx)
  local acts = e.actions or {'attack'}
  local function give(fid)
    local f = r.s.figures[fid]
    if not f or not f.alive then return end
    local move, attack, two, mp = false, false, false, T.stat(f, 'speed')
    local attacks = 0
    for _,a in ipairs(acts) do
      if a=='move' then move = true
      elseif a=='move2' then move = true; mp = 2
      elseif a=='attack' then attack = true; attacks = attacks+1
      elseif a=='move-or-attack' or a=='any' then move = true; attack = true; two = true end
    end
    if e.pick then two = true end
    local target = e.target and R.figureOf(r, e.target)
    local p = {kind='order', by=fid, figure=fid, mp=move and mp or 0, attack=attack, interrupt=true, ability='mission',
      thenAttack=(move and attack and not two) or nil, only=target}
    r.ordersDue[#r.ordersDue+1] = p
    for _=2,attacks do r.ordersDue[#r.ordersDue+1] = {kind='order', by=fid, figure=fid, mp=0, attack=true, interrupt=true, ability='mission', only=target} end
  end
  local spec = e.figure or e.group
  local by = e.by
  if not by then
    local ids = R.targets(r, spec, e, ctx)
    by = (ids[1] and r.s.figures[ids[1]].side) or 'imperial'
  end
  eachTarget(r, e, ctx, spec, give, by)
end
-- move: a figure moved some spaces (the captured officer, by the Empire), or a side's figures gain movement points.
EFFECTS.move = function(r, e, ctx)
  local s = r.s
  if e.side and e.points then
    for _,fid in ipairs(R.living(r, e.side)) do r.ordersDue[#r.ordersDue+1] = {kind='order', by=fid, figure=fid, mp=e.points, interrupt=true, ability='mission'} end
    return
  end
  local spec = e.figure
  local tok = spec and s.tokens[spec]
  local nf = spec and R.figureOf(r, spec) and s.figures[R.figureOf(r, spec)]
  if nf and nf.side=='neutral' and nf.alive then
    -- a neutral figure moved by the side that chooses, to a free square within that many spaces
    local n = e.spaces or 1
    local occ = T.occupancy(s)
    local squares = {}
    for k,sq in pairs(s.map.squares) do
      if not occ[k] and sq.terrain~='blocking' and sq.terrain~='impassable' and math.max(math.abs(sq.x-nf.x), math.abs(sq.y-nf.y))<=n then squares[#squares+1] = k end
    end
    table.sort(squares)
    if #squares==0 then return end
    R.queue(r, {by=e.by or 'imperial', kind='square', ask={kind='square', squares=squares, text=e.text or 'Where does it move?'}, pick=function(rr, at)
      local x, y = xy(at)
      T.place(rr.s, nf.id, x, y)
    end})
    return
  end
  if tok and tok.active then
    -- a neutral figure (a token on the map) moved by the side that chooses
    local n = e.spaces or 1
    local occ = T.occupancy(s)
    local squares = {}
    for k,sq in pairs(s.map.squares) do
      if not occ[k] and sq.terrain~='blocking' and sq.terrain~='impassable' and math.max(math.abs(sq.x-tok.x), math.abs(sq.y-tok.y))<=n and (sq.x~=tok.x or sq.y~=tok.y) then squares[#squares+1] = k end
    end
    table.sort(squares)
    if #squares==0 then return end
    R.queue(r, {by=e.by or 'imperial', kind='square', ask={kind='square', squares=squares, text=e.text or 'Where does it move?'}, pick=function(rr, at)
      local x, y = xy(at)
      tok.x, tok.y = x, y
      R.emit(rr, {kind='tokenMoved', token=spec, at=at})
    end})
    return
  end
  eachTarget(r, e, ctx, spec, function(fid)
    local f = s.figures[fid]
    if f then r.ordersDue[#r.ordersDue+1] = {kind='order', by=fid, figure=fid, mp=e.spaces or e.points or T.stat(f, 'speed'), interrupt=true, ability='mission'} end
  end)
end
-- place: a token put next to something (a new explosive by a crate), or a figure placed next to another.
EFFECTS.place = function(r, e, ctx)
  local s = r.s
  local to = e.to or {}
  local near = to.nextTo or to.near
  local squares = {}
  local occ = T.occupancy(s)
  if to.area then
    for _,at in ipairs((r.grid.areas or {})[to.area] or {}) do
      local sq = s.map.squares[at]
      if sq and not occ[at] and sq.terrain~='blocking' and sq.terrain~='impassable' then squares[#squares+1] = at end
    end
  end
  for _,b in ipairs(near and R.squaresOf(r, near) or {}) do
    for dx=-1,1 do for dy=-1,1 do
      local k = key(b[1]+dx, b[2]+dy)
      local sq = s.map.squares[k]
      if sq and not occ[k] and sq.terrain~='blocking' and sq.terrain~='impassable' and not listHas(squares, k) then squares[#squares+1] = k end
    end end
  end
  table.sort(squares)
  if #squares==0 then r.stats.unresolved.place = (r.stats.unresolved.place or 0)+1; return end
  if e.figure then
    local fid = (e.figure=='self' and (ctx.self or (ctx.fact and ctx.fact.figure))) or R.figureOf(r, e.figure)
    local f = fid and s.figures[fid]
    if not f or not f.alive then return end
    R.queue(r, {by=to.choice or f.side, kind='square', ask={kind='square', squares=squares, text=e.text or 'Where is it placed?'}, pick=function(rr, at)
      local x, y = xy(at)
      T.place(rr.s, fid, x, y)
    end})
    return
  end
  R.queue(r, {by=to.choice or 'imperial', kind='square', ask={kind='square', squares=squares, text=e.text or 'Where is it placed?'}, pick=function(rr, at)
    local x, y = xy(at)
    -- a token of that kind off the map comes back; otherwise a new one
    local tid = nil
    for id,t in pairs(rr.s.tokens) do if not t.active and (t.kind==e.what or id:find(e.what or '', 1, true)) and not rr.carried[id] and not tid then tid = id end end
    if not tid then tid = (e.what or 'token')..'-'..(#rr.s.tokenOrder+1); rr.s.tokens[tid] = {id=tid, kind=e.what or 'token'}; rr.s.tokenOrder[#rr.s.tokenOrder+1] = tid end
    local t = rr.s.tokens[tid]
    t.x, t.y, t.active = x, y, true
    R.emit(rr, {kind='tokenPlaced', token=tid, at=at})
  end})
end
-- switchSide: a figure or group changes side (a neutral figure on the map as a token becomes a figure of that side).
EFFECTS.switchSide = function(r, e, ctx)
  local s = r.s
  local spec = e.figure or e.group
  for _,id in ipairs(type(spec)=='table' and spec or {spec}) do
    local tok = s.tokens[id]
    local mf = R.missionFigure(r, id)
    local onMap = R.figureOf(r, id) and s.figures[R.figureOf(r, id)] and s.figures[R.figureOf(r, id)].alive
    -- a token standing for a mission figure not on the map yet (Imperial Hospitality's captive): the figure takes its place
    if tok and mf and tok.active~=false and not onMap then
      tok.active = false
      R.emit(r, {kind='tokenRemoved', token=id, why='figure'})
      local at = R.freeSquareNear(r, tok.x, tok.y)
      if at then R.placeMissionFigure(r, mf, at, {side=e.to}) end
      r.neutral[id] = nil
    else
      for _,fid in ipairs(R.figuresNamed(r, id)) do R.switchSide(r, s.figures[fid], e.to) end
    end
    r.controller[id] = e.controller
  end
end
EFFECTS.modify = function(r, e, ctx)
  local fid = R.figureOf(r, e.figure)
  local f = fid and r.s.figures[fid]
  if f then R.modFigure(r, f, {mods=e.mods})
  else r.pendingMods[e.figure] = e.mods end
end

-- Rolls and tests ----------------------------------------------------------------------------------------------------------
-- roll: dice rolled (at a figure the Empire picks, when the effect names a side), then its effects with what they show.
EFFECTS.roll = function(r, e, ctx)
  local function go(chosen)
    local roll = T.rollPool(e.dice or {}, r.random)
    local tot = T.totals(roll)
    local c = {fact=ctx.fact, event=ctx.event, rolled=tot, chosen=chosen, centre=e.cannon or e.of or (ctx.fact and ctx.fact.door), subject=chosen}
    R.emit(r, {kind='rolled', dice=e.dice, roll=roll, totals=tot, at=chosen})
    R.applyNested(r, e.effects, c, 'roll')
  end
  if e.target=='rebel' or e.target=='imperial' then
    local ids = R.living(r, e.target)
    if e.cannon then
      local keepList = {}
      for _,id in ipairs(ids) do
        local d = R.distanceTo(r, id, e.cannon)
        if d then keepList[#keepList+1] = id end
      end
      ids = keepList
    end
    if #ids==0 then return end
    local options = {}
    for _,id in ipairs(ids) do options[#options+1] = {id=id, text=r.s.figures[id].unit.name..' ('..id..')'} end
    R.queue(r, {by=e.target=='rebel' and 'imperial' or 'rebel', kind='choose', ask={kind='choose', effect={text=e.text or 'Which figure is the target?', options=options}},
      pick=function(rr, id) go(id) end})
  else
    go(ctx.chosen or (ctx.fact and ctx.fact.figure))
  end
end
-- test: each figure it names tests an attribute; its pass or fail effects follow, with that figure as "that hero".
EFFECTS.test = function(r, e, ctx)
  local ids = R.targets(r, e.who or e.figure, e, ctx)
  if #ids==0 then r.stats.unresolved.test = (r.stats.unresolved.test or 0)+1; return end
  for _,fid in ipairs(ids) do
    local f = r.s.figures[fid]
    if f and f.alive then
      local passed = R.takeTest(r, f, {attributes=e.attributes, successes=e.successes or 1}, e.target)
      local c = {fact=ctx.fact, event=ctx.event, subject=fid, chosen=fid}
      R.applyNested(r, passed and e.pass or e.fail, c, passed and 'pass' or 'fail')
    end
  end
end

return R

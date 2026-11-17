-- Imperial Assault players: what both players measure. Pure Lua 5.2 with no Tabletop Simulator calls. Needs the
-- tactics (IATactics) loaded first.
--
-- IAEval.dealt(s, f, t, distance, o)  -> {ev=, p={[damage]=probability}}: the damage figure f's attack would deal to t
--   at that distance, worked out exactly from the dice (every face of every die), spending surges as well as they can
--   be spent. o.focused adds the green die of Focus; o.remove takes one die out of the defence pool (Precise Strike).
--   Cached, so asking again is cheap.
-- IAEval.counts(s, squares)           -> {['x,y']=spaces}: spaces counted from those squares, as the rules count them.
-- IAEval.at(ctx, f, x, y, fn)         -> fn's result with figure f standing at (x, y) for the moment.
-- IAEval.sees(ctx, f, x, y, t)        -> could f, standing at (x, y), see figure t? Cached for one decision.
-- IAEval.context(s)                   -> a fresh cache for one decision.
-- Objects (terminals and doors a mission lets figures attack) are the tactics' own (IATactics.addObject, s.objects):
-- IATactics.thing(s, id) gives a figure or an object.
IAEval = IAEval or {}
local E = IAEval
local T = IATactics
local key = T.key

function E.isObject(f) return f.object==true or (f.unit~=nil and f.unit.object==true) end
-- The objects still standing, in the order the mission added them.
function E.objects(s)
  local out = {}
  for _,id in ipairs(s.objectOrder or {}) do local o = s.objects[id]; if o.alive then out[#out+1] = o end end
  return out
end
-- An object's extra block while a figure of the named side stands next to it (blockBeside).
function E.besideBlock(s, t)
  local b = t.blockBeside
  if not b then return 0 end
  for _,id in ipairs(s.order) do
    local o = s.figures[id]
    if o.alive and o.side==b.side and T.adjacent(s, id, t.id) then return b.amount or 1 end
  end
  return 0
end
function E.living(s, side, objects)
  local out = {}
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if f.alive and (side==nil or f.side==side) and (objects==nil or E.isObject(f)==objects) then out[#out+1] = f end
  end
  return out
end
function E.left(f) return T.stat(f, 'health')-f.damage end

-- Each player's own memo ------------------------------------------------------------------------------------------
-- What IAEval works out once and keeps (dice outcomes, attack odds, die averages) is kept apart for each player, so the
-- Empire's and the Rebels' players never share a table one writes and the other reads. A player names itself as its
-- decision starts (IAEval.use('imperial') or IAEval.use('rebel')); anything else uses 'other'.
local memos = {}
local current = 'other'
local function freshMemo() return {outcomes={}, dealt={}, dealtCount=0, means={}} end
function E.use(who)
  current = who or 'other'
  memos[current] = memos[current] or freshMemo()
  return memos[current]
end
local function memo() return memos[current] or E.use(current) end
-- The name of the memo in use, so a caller that switches memos can put the previous one back.
function E.current() return current end
function E.memoOf(who) return memos[who] end
function E.forget(who) memos[who] = nil end
-- For tests: put a table in place of a player's memo, and give back the one that was there.
function E.swapMemo(who, t) local was = memos[who]; memos[who] = t; return was end

-- Dice ---------------------------------------------------------------------------------------------------------
-- Every result a pool can roll, with its chance: attack pools as {d=damage, s=surge, a=accuracy, p=}, defence pools
-- as {b=block, e=evade, o=dodge, p=}.
local function outcomes(pool, attack)
  local k = (attack and 'a:' or 'd:')..table.concat(pool, '+')
  local outcomeCache = memo().outcomes
  if outcomeCache[k] then return outcomeCache[k] end
  local dist = {['0,0,0']={0, 0, 0, 1}}
  for _,colour in ipairs(pool) do
    local faces = T.DICE[colour].faces
    local nextDist = {}
    for _,v in pairs(dist) do
      for _,face in ipairs(faces) do
        local x, y, z = nil, nil, nil
        if attack then x, y, z = v[1]+(face.damage or 0), v[2]+(face.surge or 0), v[3]+(face.accuracy or 0)
        else x, y, z = v[1]+(face.block or 0), v[2]+(face.evade or 0), v[3]+(face.dodge or 0) end
        local nk = x..','..y..','..z
        local e = nextDist[nk]
        if e then e[4] = e[4]+v[4]/#faces else nextDist[nk] = {x, y, z, v[4]/#faces} end
      end
    end
    dist = nextDist
  end
  local list = {}
  for _,v in pairs(dist) do
    if attack then list[#list+1] = {d=v[1], s=v[2], a=v[3], p=v[4]} else list[#list+1] = {b=v[1], e=v[2], o=v[3], p=v[4]} end
  end
  table.sort(list, function(a, b) if attack then return a.d*1000+a.s*100+a.a < b.d*1000+b.s*100+b.a end return a.b*1000+a.e*100+a.o < b.b*1000+b.e*100+b.o end)
  outcomeCache[k] = list
  return list
end
E.outcomes = outcomes

-- Each way of spending surges on the abilities that change damage or accuracy: {cost=, damage=, accuracy=, pierce=}.
local function spendings(abilities)
  local out = {{cost=0, damage=0, accuracy=0, pierce=0}}
  for _,ab in ipairs(abilities) do
    if (ab.strain or 0)==0 and ((ab.damage or 0)>0 or (ab.accuracy or 0)>0 or (ab.pierce or 0)>0) then
      local n = #out
      for i=1,n do
        local o = out[i]
        out[#out+1] = {cost=o.cost+(ab.cost or 1), damage=o.damage+(ab.damage or 0), accuracy=o.accuracy+(ab.accuracy or 0), pierce=o.pierce+(ab.pierce or 0)}
      end
    end
  end
  return out
end

function E.dealt(s, f, t, distance, o)
  o = o or {}
  local w = f.unit.attack
  if not w then return {ev=0, p={[0]=1}} end
  -- Arsenal: the attacker picks its dice for each attack (o.pool, colours joined by '+'); asked about an attack not yet
  -- chosen, the best pool the weapon allows.
  if not w.dice and not o.pool then
    local best = nil
    for _,pl in ipairs(T.pools(w)) do
      if pl then
        local d = E.dealt(s, f, t, distance, {focused=o.focused, remove=o.remove, pool=pl})
        if not best or d.ev>best.ev then best = d end
      end
    end
    return best or {ev=0, p={[0]=1}}
  end
  local pool = {}
  if o.pool then for c in o.pool:gmatch('[^+]+') do pool[#pool+1] = c end
  else for i,c in ipairs(w.dice) do pool[i] = c end end
  local focused = o.focused
  if focused==nil then focused = f.conditions.focused==true end
  if focused then pool[#pool+1] = 'green' end
  local def = {}
  for i,c in ipairs(t.unit.defence or {}) do def[i] = c end
  if o.remove then table.remove(def, o.remove) end
  local melee = w.type=='melee'
  local need = melee and 0 or (distance or 99)+(t.conditions.hidden and 2 or 0)
  local cunning = t.unit.abilities~=nil and T.ability(t, 'cunning')~=nil
  local extraBlock = (t.unit.block or 0)+E.besideBlock(s, t)
  -- The mission's attack bonuses for this attacker against this target (a Saboteur's surge against Target of
  -- Opportunity's Archive door), as the tactics add them to the attack.
  local bd, ba, bs, bp = 0, 0, 0, 0
  for _,b in ipairs(s.bonuses or {}) do
    if (b.target==nil or b.target==t.id) and (b.side==nil or b.side==f.side) and (b.attacker==nil or b.attacker==f.id) then
      bd, ba, bs, bp = bd+(b.damage or 0), ba+(b.accuracy or 0), bs+(b.surge or 0), bp+(b.pierce or 0)
      extraBlock = extraBlock+(b.block or 0)
    end
  end
  local k = table.concat({f.unit.name, table.concat(pool, '+'), table.concat(def, '+'), extraBlock, melee and 'm' or need,
    f.conditions.weakened and 'w' or '', t.conditions.weakened and 'W' or '', cunning and 'c' or '', f.conditions.hidden and 'h' or '',
    bd..'/'..ba..'/'..bs..'/'..bp}, '|')
  local mm = memo()
  local hit = mm.dealt[k]
  if hit then return hit end
  local spends = spendings(T.surgeAbilities(f))
  local atk, dfn = outcomes(pool, true), outcomes(def, false)
  local p, ev = {}, 0
  for _,a in ipairs(atk) do
    for _,d in ipairs(dfn) do
      local best = 0
      if d.o==0 then
        local evade = math.max(0, d.e-(t.conditions.weakened and 1 or 0))
        local surge = a.s+bs+(f.conditions.hidden and 1 or 0)-(f.conditions.weakened and 1 or 0)
        surge = math.max(0, math.max(0, surge)-evade)
        local block = d.b+extraBlock+(cunning and evade or 0)
        for _,sp in ipairs(spends) do
          if sp.cost<=surge and (melee or a.a+ba+(w.accuracy or 0)+sp.accuracy>=need) then
            local dealt = math.max(0, a.d+bd+sp.damage-math.max(0, block-(w.pierce or 0)-bp-sp.pierce))
            if dealt>best then best = dealt end
          end
        end
      end
      local pr = a.p*d.p
      p[best] = (p[best] or 0)+pr
      ev = ev+best*pr
    end
  end
  hit = {ev=ev, p=p}
  mm.dealtCount = mm.dealtCount+1
  if mm.dealtCount>4000 then mm.dealt, mm.dealtCount = {}, 0 end
  mm.dealt[k] = hit
  return hit
end

-- The chance a result deals at least n.
function E.atLeast(d, n)
  local total = 0
  for k,pr in pairs(d.p) do if k>=n then total = total+pr end end
  return total
end

-- The expected value of what a result does to target t: damage up to what it has left counts perDamage each (worth
-- more against a figure with little health, as worth = cost per health point for a deployment card), and taking the
-- last point (a hero wounded, a figure defeated, an object destroyed) counts finish.
function E.expected(d, left, perDamage, finish)
  local v = 0
  for k,pr in pairs(d.p) do
    v = v+pr*(perDamage*math.min(k, left)+(k>=left and finish or 0))
  end
  return v
end

-- Spaces --------------------------------------------------------------------------------------------------------
-- Spaces counted from a set of squares, through figures and difficult terrain (Counting Spaces), as far as the map goes.
function E.counts(s, squares)
  local prep = T.prepared(s).count
  local dist, queue, head = {}, {}, 1
  for _,sq in ipairs(squares) do local k = key(sq[1], sq[2]); if dist[k]==nil then dist[k] = 0; queue[#queue+1] = sq end end
  while head<=#queue do
    local sq = queue[head]; head = head+1
    local k = key(sq[1], sq[2])
    local row = prep[k]
    if row then
      for i,dir in ipairs(T.DIRECTIONS) do
        local nx, ny = sq[1]+dir[1], sq[2]+dir[2]
        local nk = key(nx, ny)
        if row[i] and dist[nk]==nil then dist[nk] = dist[k]+1; queue[#queue+1] = {nx, ny} end
      end
    end
  end
  return dist
end

-- Movement points from a set of squares for a small figure, ignoring other figures: the walking distance a hero has
-- to cover (closed doors stop it, difficult terrain costs 2).
function E.walk(s, squares, free)
  local prep = T.prepared(s)[free and 'free' or 'move']
  local dist, queue = {}, {}
  for _,sq in ipairs(squares) do local k = key(sq[1], sq[2]); dist[k] = 0; queue[#queue+1] = {sq[1], sq[2], 0} end
  while #queue>0 do
    local bi = 1
    for i=2,#queue do if queue[i][3]<queue[bi][3] then bi = i end end
    local q = table.remove(queue, bi)
    local k = key(q[1], q[2])
    if q[3]==dist[k] then
      local row = prep[k]
      if row then
        for i,dir in ipairs(T.DIRECTIONS) do
          local nx, ny = q[1]+dir[1], q[2]+dir[2]
          local nk = key(nx, ny)
          local sq = s.map.squares[nk]
          if row[i] and sq and (free or (sq.terrain~='blocking' and sq.terrain~='impassable')) then
            local c = q[3]+((not free and sq.terrain=='difficult') and 2 or 1)
            if dist[nk]==nil or c<dist[nk] then dist[nk] = c; queue[#queue+1] = {nx, ny, c} end
          end
        end
      end
    end
  end
  return dist
end

-- Hypothetical positions ----------------------------------------------------------------------------------------------
function E.context(s) return {s=s, sight={}, counts={}} end

function E.at(ctx, f, x, y, fn)
  local ox, oy = f.x, f.y
  f.x, f.y = x, y
  local ok, a, b = pcall(fn)
  f.x, f.y = ox, oy
  if not ok then error(a, 0) end
  return a, b
end

-- Could f, standing at (x, y), see t (to its square space, if given)? And t see f there, for the reverse.
function E.sees(ctx, f, x, y, t, space)
  local k = f.id..'@'..x..','..y..'>'..t.id..(space or '')
  local v = ctx.sight[k]
  if v==nil then
    v = E.at(ctx, f, x, y, function() return T.sight(ctx.s, f.id, t.id, space)==true end)
    ctx.sight[k] = v
  end
  return v
end
function E.seenBy(ctx, f, x, y, t)
  local k = t.id..'>'..f.id..'@'..x..','..y
  local v = ctx.sight[k]
  if v==nil then
    v = E.at(ctx, f, x, y, function() return T.sight(ctx.s, t.id, f.id)==true end)
    ctx.sight[k] = v
  end
  return v
end
function E.adjacentAt(ctx, f, x, y, t)
  return E.at(ctx, f, x, y, function() return T.adjacent(ctx.s, f.id, t.id) end)
end

-- Spaces counted from figure t's squares (cached for the decision).
function E.countsFrom(ctx, t)
  local c = ctx.counts[t.id]
  if not c then c = E.counts(ctx.s, T.squaresOf(t)); ctx.counts[t.id] = c end
  return c
end

-- Could f, at (x, y), attack t now? Melee: next to it, or within 2 and in sight with Reach. Ranged: in sight (and,
-- for the odds, within range is part of the dice). Awkward figures can't target figures next to them.
function E.canTarget(ctx, f, x, y, t)
  local w = f.unit.attack
  if not w then return false end
  if w.type=='melee' then
    if E.adjacentAt(ctx, f, x, y, t) then return true end
    if w.reach then
      local d = E.countsFrom(ctx, t)[key(x, y)]
      return d~=nil and d<=2 and E.sees(ctx, f, x, y, t)
    end
    return false
  end
  if w.awkward and E.adjacentAt(ctx, f, x, y, t) then return false end
  return E.sees(ctx, f, x, y, t)
end

-- Spaces from (x, y) to t, as counted from t.
function E.spaces(ctx, x, y, t) return E.countsFrom(ctx, t)[key(x, y)] or 99 end

-- Attack steps both players share ----------------------------------------------------------------------------
-- What spending surges this way does, given the dice as they lie: shared with the Rebel player.
function E.surgeOutcome(s, p, spend)
  local f, t = s.figures[p.attacker], T.thing(s, p.target)
  local w = p.weapon or f.unit.attack
  local abilities = T.surgeAbilities(f, p.weapon, p)
  local r = p.result
  local damage, accuracy, pierce = r.damage, r.accuracy+(w.accuracy or 0), w.pierce or 0
  local fx = {heal=0, recover=0, blast=0, cleave=0, strain=0, bleed=w.bleed}
  for _,i in ipairs(spend or {}) do
    local ab = abilities[i]
    damage = damage+(ab.damage or 0); accuracy = accuracy+(ab.accuracy or 0); pierce = pierce+(ab.pierce or 0)
    fx.heal = fx.heal+(ab.heal or 0); fx.recover = fx.recover+(ab.recover or 0); fx.strain = fx.strain+(ab.strain or 0)
    fx.blast = math.max(fx.blast, ab.blast or 0); fx.cleave = math.max(fx.cleave, ab.cleave or 0)
    for _,k in ipairs({'stun', 'bleed', 'weaken', 'focus'}) do if ab[k] then fx[k] = true end end
  end
  local needed = p.melee and 0 or (p.distance or math.huge)+(p.hidden and 2 or 0)
  local missed = r.dodge>0 or (not p.melee and accuracy<needed)
  local dealt = missed and 0 or math.max(0, damage-math.max(0, r.block-pierce))
  return {dealt=dealt, missed=missed, fx=fx, attacker=f, target=t}
end

-- The value of a known result to the attacking side: harm(target, n) says what n damage to a figure is worth.
function E.bestSpend(s, legal, harm, extra)
  local p = s.pending
  local best, choice = -math.huge, nil
  for _,o in ipairs(legal) do
    local out = E.surgeOutcome(s, p, o.spend)
    local fx, f, t = out.fx, out.attacker, out.target
    local v = harm(t, out.dealt)
    if out.dealt>0 then
      if fx.blast>0 then
        for _,id in ipairs(s.order) do
          local x = s.figures[id]
          if x.alive and x.id~=t.id and T.adjacent(s, id, t.id, p.space) then v = v+harm(x, fx.blast) end
        end
        for _,x in ipairs(E.objects(s)) do
          if x.id~=t.id and T.adjacent(s, x.id, t.id, p.space) then v = v+harm(x, fx.blast) end
        end
      end
      v = v+extra(out)
    end
    v = v+(fx.heal>0 and math.min(fx.heal, f.damage) or 0)*0.8
    if T.isHero(f) then v = v+math.min(fx.recover, f.strain)*0.8-fx.strain*1.5 end
    v = v-0.01*#o.spend -- the same result for fewer surges reads better at the table
    if v>best then best, choice = v, o end
  end
  return choice
end

-- Rerolls: the die furthest below what its colour rolls on average, if any is.
local function dieWorth(face, attack)
  if attack then return (face.damage or 0)+0.6*(face.surge or 0)+0.25*(face.accuracy or 0) end
  return (face.block or 0)+0.7*(face.evade or 0)+3*(face.dodge or 0)
end
local function dieMean(colour, attack)
  local k = colour..(attack and 'a' or 'd')
  local meanCache = memo().means
  if not meanCache[k] then
    local total = 0
    for _,face in ipairs(T.DICE[colour].faces) do total = total+dieWorth(face, attack) end
    meanCache[k] = total/#T.DICE[colour].faces
  end
  return meanCache[k]
end
function E.chooseReroll(s, legal, strainCost)
  local p = s.pending
  local side = p.stage=='rerolls' and 'attack' or 'defence'
  local best, choice, none = 0.15, nil, nil
  for _,o in ipairs(legal) do
    if o.ability then
      local die = p.rolls[side][o.die]
      local gain = dieMean(die.colour, side=='attack')-dieWorth(T.DICE[die.colour].faces[die.face], side=='attack')
      if o.ability=='foresight' then gain = gain-(strainCost or 0) end
      if gain>best then best, choice = gain, o end
    else none = o end
  end
  return choice or none
end


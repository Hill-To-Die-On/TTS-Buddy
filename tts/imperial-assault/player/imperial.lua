-- Buddy's Imperial player for Imperial Assault: a rules-based player that only ever returns one of the legal choices
-- (IATactics.legal, with the mission's locks applied). Pure Lua 5.2 with no Tabletop Simulator calls. Needs the
-- tactics, IAEval and IAView loaded first (player/files.json).
--
-- IAImperial.choose(s, tracker, view, settings) -> one choice from view.legal (or IATactics.legal(s))
--   It reads the board from the tactics state (all public) and everything else from the view: what the mission's
--   endings make it protect, how long it has to hold out, and the reserves and events only the Empire knows about.
--   It never uses dice it hasn't seen: the rules roll; the player is given no random function.
-- IAImperial.question(s, tracker, view, ask, settings) -> a lettered question for a bigger choice, with the
--   rules-based answer: {kind=, text=, options={{letter='A', text=, ...}, ...}, answer='A'}. The Node side can put
--   it to a stronger model or a desktop assistant through the assistant route; IAImperial.answer(q, letter) gives
--   the option for a letter, and the rules-based one for a letter it didn't offer (or none). Kinds (ask.kind):
--     threat       how to spend threat in the status phase: plans of deployments and reinforcements (ask.points,
--                  ask.hand = cards in hand {card=, unit=})
--     deployPoint  which point a group deploys at (ask.points, ask.unit)
--     deployArea   where in an area a group deploys (ask.squares, ask.unit)
--     choose       a mission's choice for the Empire (ask.effect, a choose effect)
--     stage        any other list of choices, such as agenda cards or upgrades between missions (ask.choices, each
--                  {id=, text=, value=}): the rules-based answer is the highest value, then the first
-- The Imperial team plan (strategy S5): when the view's hidden part holds a plan copy (view.hidden.plan, from
--   IAImperialPlan.team; only with IAMatch.new{imperialPlan=true}), each group's intent adds IASituation.steer's terms
--   (nearer its place, standing on a capture site or the Rebels' way out, damage on its target) and every attack on the
--   plan's focus, the Rebels' runner, adds IASituation.focus's term. With no plan every term is 0.
-- IAImperial.DEFAULTS are the weights, by name, as Horrified's Buddy keeps them, so they can be tuned in the
-- benchmark and kept in game memory; IAImperial.settings(t) merges stored ones over the defaults and checks them.
IAImperial = IAImperial or {}
local P = IAImperial
local T, E = IATactics, IAEval
local key = T.key

P.DEFAULTS = {
  damage = 4,          -- each point of damage dealt to a hero
  wound = 14,          -- wounding a hero
  withdraw = 10,       -- withdrawing a wounded hero
  lastHero = 20,       -- more for wounding the last unwounded hero, when that wins the mission
  stun = 3,            -- stunning a hero (it can't attack until it spends an action)
  bleed = 1.5,         -- making a hero bleed
  focus = 2,           -- becoming focused (a green die on the next attack)
  worth = 2.5,         -- what each threat point of an Imperial figure is worth keeping on the map
  exposure = 0.6,      -- how much a hero's expected attack on a figure where it stands counts against standing there
  guard = 5,           -- standing next to a terminal under threat (it gains a block)
  screen = 3,          -- being near the most threatened terminal (halving each space further)
  blockDoor = 8,       -- standing in a doorway the heroes need to open, while it is shut
  approach = 2,        -- staying within reach of the heroes for the next round
  reach = 5,           -- the spaces from the nearest hero that count as within reach
  squad = 1,           -- a Trooper next to another Trooper (Squad Training)
  officerRange = 0.6,  -- each friendly figure within 2 spaces of the Officer (Order)
  orderGain = 1,       -- the least a figure must gain for the Officer to order it rather than act itself
  waste = 1,           -- each action left unused at the end of an activation
  urgent = 5,          -- a terminal with a hero within this many spaces is under threat
  reinforceNear = 4,   -- the spaces from the nearest hero a reinforcement should arrive within
  holdThreat = 0,      -- threat kept back each status phase (none: threat buys nothing else in a mission yet)
  doorDelay = 1.5,     -- a locked door's health counts this much while heroes are outside it
  objectHealth = 1,    -- each point of health added to a threatened terminal
  destroy = 2,         -- each point of damage to an object the Empire's own ending needs destroyed, per point a hero's is worth
  newPoint = 1,        -- a deployment point opened
  candidates = 10,     -- squares looked at closely for each move (the rest are ranked by a quick score)
}
local WHOLE = {candidates=true, reach=true, urgent=true, reinforceNear=true, holdThreat=true}

-- Settings read back from game memory: any name not given takes the built-in value; an unknown name or a value out
-- of range means none are used (nil and why).
function P.settings(t)
  local out = {}
  for k,v in pairs(P.DEFAULTS) do out[k] = v end
  for k,v in pairs(t or {}) do
    if P.DEFAULTS[k]==nil then return nil, 'unknown setting '..tostring(k) end
    if type(v)~='number' or v~=v or v<0 or v>1000 then return nil, k..' must be a number from 0 to 1000' end
    if WHOLE[k] and v~=math.floor(v) then return nil, k..' must be a whole number' end
    out[k] = v
  end
  if out.candidates<1 then return nil, 'candidates must be at least 1' end
  return out
end

-- The decision's context ------------------------------------------------------------------------------------------
local function isHeroSide(f) return f.side=='rebel' end
local function worthOf(f)
  if E.isObject(f) then return 0 end
  return (f.unit.cost or 3)/(f.unit.figures or 1)
end

local function contextFor(s, view, set)
  local c = E.context(s)
  c.view, c.set = view or IAView.bare(s, 'imperial'), set
  c.heroes = E.living(s, 'rebel')
  c.imps = E.living(s, 'imperial', false)
  c.unwounded = 0
  for _,h in ipairs(c.heroes) do if T.isHero(h) and not h.wounded then c.unwounded = c.unwounded+1 end end
  c.destroy = {}
  for _,id in ipairs((c.view.goals or {}).destroy or {}) do c.destroy[id] = true end
  -- Heroes no Imperial figure can walk to (behind doors only the Empire's attacks open): its doors are worth breaking.
  c.heroesShut = false
  if #c.heroes>0 and #c.imps>0 then
    local starts = {}
    for _,f in ipairs(c.imps) do for _,sq in ipairs(T.squaresOf(f)) do starts[#starts+1] = sq end end
    local ok, walk = pcall(E.walk, s, starts, false)
    if ok and walk then
      local reached = false
      for _,h in ipairs(c.heroes) do
        for _,sq in ipairs(T.squaresOf(h)) do for _,d in ipairs(T.DIRECTIONS) do if walk[key(sq[1]+d[1], sq[2]+d[2])] then reached = true end end end
      end
      c.heroesShut = not reached
    end
  end
  c.protect = {}
  for _,id in ipairs((c.view.goals or {}).protect or {}) do
    local o = T.thing(s, id)
    if o and o.alive then c.protect[#c.protect+1] = o end
  end
  -- How threatened each terminal is: 1 with a hero within `urgent` spaces, less the further the nearest hero is.
  c.urgency = {}
  for _,o in ipairs(c.protect) do
    local near = 99
    local counts = E.countsFrom(c, o)
    for _,h in ipairs(c.heroes) do
      for _,sq in ipairs(T.squaresOf(h)) do near = math.min(near, counts[key(sq[1], sq[2])] or 99) end
    end
    c.urgency[o.id] = near<=set.urgent and 1 or (near>=99 and 0.15 or set.urgent/near)
    if not c.mostUrgent or c.urgency[o.id]>c.urgency[c.mostUrgent.id] then c.mostUrgent = o end
  end
  -- The Imperial team plan (strategy S5): each group's intent, from the plan copy in the view's hidden part.
  c.intent = {}
  local plan = c.view.hidden and c.view.hidden.plan
  if type(plan)=='table' and IASituation and IASituation.steer then
    for _,i in ipairs(plan.intents or {}) do if i.piece~=nil then c.intent[i.piece] = i end end
    c.plan = plan
  end
  -- Doorways the heroes need: a shut door with a terminal behind it that no hero can walk to. The squares beside it on
  -- the heroes' side are worth standing in, so no hero can open it.
  c.doorway = {}
  if #c.protect>0 and #c.heroes>0 then
    local starts = {}
    for _,h in ipairs(c.heroes) do for _,sq in ipairs(T.squaresOf(h)) do starts[#starts+1] = sq end end
    local walk = E.walk(s, starts, false)
    for id,door in pairs(s.map.doors) do
      if not s.doors[id].open and s.allow[id]~=false then
        local cut = false
        for _,o in ipairs(c.protect) do
          local reached = false
          for _,sq in ipairs(T.squaresOf(o)) do
            for _,d in ipairs(T.DIRECTIONS) do if walk[key(sq[1]+d[1], sq[2]+d[2])] then reached = true end end
          end
          if not reached then cut = true end
        end
        if cut then for k in pairs(door.squares) do if walk[k] then c.doorway[k] = true end end end
      end
    end
  end
  return c
end

-- The team plan's terms (strategy S5) ----------------------------------------------------------------------------
-- The intent for an Imperial figure's group, and IASituation.steer's term for one option under it. With no plan in
-- the view, every term is 0, so the floor plays as it did before S5.
local function intentOf(c, f)
  if not c.intent or not f then return nil end
  return c.intent[f.group] or c.intent[f.id]
end
local function steer(i, option)
  if not i then return 0 end
  return IASituation.steer(i, option)
end
-- Standing at (x, y): walking spaces to a working intent's place (less the reach the work needs), to the figure a
-- hunt names, or to the group a screen covers.
local function planPlace(c, f, x, y)
  local i = intentOf(c, f)
  if not i or (i.weight or 0)<=0 then return 0 end
  local spaces, opt = nil, {type='place'}
  if (i.task=='work' or i.task=='enable') and type(i.place)=='table' and #i.place>0 then
    c.planCounts = c.planCounts or {}
    local counts = c.planCounts[i.target]
    if not counts then
      -- a hunt follows its figures where they stand now, not where they stood when the plan was made
      local place = i.place
      if i.kind=='hunt' and type(i.figures)=='table' then
        place = {}
        for _,fid in ipairs(i.figures) do
          local t = c.s.figures[fid]
          if t and t.alive then for _,sq in ipairs(T.squaresOf(t)) do place[#place+1] = sq end end
        end
      end
      counts = E.counts(c.s, place)
      c.planCounts[i.target] = counts
    end
    local d = counts[key(x, y)]
    if d then
      local reach = 1
      if i.kind=='destroy' or i.kind=='hunt' then
        local w = f.unit.attack
        reach = (w and w.type=='ranged') and 4 or ((w and w.reach) and 2 or 1)
      elseif i.kind=='stand' or i.block then reach = 0; opt.hold = true
      elseif i.object~=nil and c.s.map.doors[i.object] then reach = 0 end
      spaces = math.max(0, d-reach)
      if i.kind=='hunt' then opt.chase = true end
    end
  elseif (i.task=='screen' or i.task=='escort') and i.target~=nil then
    local g = c.s.groups and c.s.groups[i.target]
    for _,fid in ipairs(g and g.figures or {}) do
      local tf = c.s.figures[fid]
      if tf and tf.alive and tf.id~=f.id then
        local d = math.max(math.abs(tf.x-x), math.abs(tf.y-y))
        if not spaces or d<spaces then spaces = d end
      end
    end
  end
  if spaces==nil then return 0 end
  opt.spaces = spaces
  return steer(i, opt)
end

-- What an attack is worth --------------------------------------------------------------------------------------
local function floorAttackValue(c, f, t, distance, o)
  local set = c.set
  if E.isObject(t) then
    -- an object the Empire's ending needs destroyed; or a door in its way it may break down
    if c.destroy and c.destroy[t.id] then return E.expected(E.dealt(c.s, f, t, distance, o), E.left(t), set.damage*(set.destroy or 2), set.wound) end
    if t.door and (t.by=='imperial' or t.by=='any') and (c.heroesShut or next(c.destroy or {})) then
      return E.expected(E.dealt(c.s, f, t, distance, o), E.left(t), set.damage*0.5*math.max(1, (set.destroy or 2)/2), set.wound*0.5)
    end
    return -1
  end
  if t.side==f.side then return -1 end
  local d = E.dealt(c.s, f, t, distance, o)
  local left = E.left(t)
  if T.isHero(t) then
    local finish = t.wounded and set.withdraw or set.wound
    if not t.wounded and c.unwounded==1 and c.view.goals.woundAll then finish = finish+set.lastHero end
    return E.expected(d, left, set.damage, finish)
  end
  return E.expected(d, left, set.damage*0.6, set.wound*0.5)
end
-- The floor's value, plus the plan's term when the target is the intent's (its object, or a figure its hunt names).
local function named(list, id)
  for _,x in ipairs(type(list)=='table' and list or {}) do if x==id then return true end end
  return false
end
local function attackValue(c, f, t, distance, o)
  local v = floorAttackValue(c, f, t, distance, o)
  if not c.plan or t.side==f.side then return v end
  local i = intentOf(c, f)
  local mine = i and (i.weight or 0)>0 and (t.id==i.object or named(i.figures, t.id))
  if E.isObject(t) and not (t.by=='imperial' or t.by=='any') then mine = false end
  local focus = c.plan.focus~=nil and t.id==c.plan.focus
  if not mine and not focus then return v end
  local d = E.dealt(c.s, f, t, distance, o)
  local option = {type='attack', target=t.id, ev=d.ev}
  local extra = IASituation.focus(c.plan, option)
  if mine then extra = extra+steer(i, option) end
  return math.max(v, 0)+extra
end

-- The best attack figure f could make from (x, y): its value and the target.
local function bestAttackFrom(c, f, x, y, o)
  local best, target = 0, nil
  for _,h in ipairs(c.heroes) do
    if E.canTarget(c, f, x, y, h) then
      local v = attackValue(c, f, h, E.spaces(c, x, y, h), o)
      if v>best then best, target = v, h end
    end
  end
  return best, target
end

-- How much the heroes could hurt figure f standing at (x, y) before it moves again: each hero's expected attack, if it
-- could get one in (melee heroes within their speed plus one, ranged heroes in sight or close), in threat worth lost.
local function exposureAt(c, f, x, y)
  if E.isObject(f) then return 0 end
  local total = 0
  local health = T.stat(f, 'health')
  local left = E.left(f)
  local per = c.set.worth*worthOf(f)
  for _,h in ipairs(c.heroes) do
    local w = h.unit.attack
    if w then
      local spaces = E.spaces(c, x, y, h)
      local chance = 0
      local speed = T.stat(h, 'speed')
      if w.type=='melee' then
        chance = spaces<=speed+1+(w.reach and 1 or 0) and 1 or (spaces<=speed+3 and 0.4 or 0)
      elseif spaces<=speed+6 then
        chance = E.seenBy(c, f, x, y, h) and 1 or 0.35
      end
      if chance>0 then
        local d = E.dealt(c.s, h, f, w.type=='melee' and 1 or math.max(1, spaces-speed))
        total = total+chance*E.expected(d, left, per/health, per)
      end
    end
  end
  return total*c.set.exposure
end

-- What standing at (x, y) is worth to figure f, with or without an attack still to come this activation.
local function quickValue(c, f, x, y)
  local set = c.set
  local v = 0
  local k = key(x, y)
  for _,o in ipairs(c.protect) do
    local d = E.countsFrom(c, o)[k] or 99
    if d<=1 then v = v+set.guard*c.urgency[o.id] end
  end
  if c.mostUrgent then
    local d = E.countsFrom(c, c.mostUrgent)[k] or 99
    v = v+set.screen*c.urgency[c.mostUrgent.id]*0.5^math.max(0, d-1)
  end
  if c.doorway[k] then v = v+set.blockDoor end
  local near = 99
  for _,h in ipairs(c.heroes) do near = math.min(near, E.spaces(c, x, y, h)) end
  if near<99 then v = v+set.approach*0.7^math.max(0, near-set.reach) end
  if T.hasTrait(f, 'trooper') then
    for _,o in ipairs(c.imps) do
      if o.id~=f.id and T.hasTrait(o, 'trooper') and math.max(math.abs(o.x-x), math.abs(o.y-y))<=1 then v = v+set.squad break end
    end
  end
  if T.ability(f, 'order') or T.ability(f, 'executive-order') then
    for _,o in ipairs(c.imps) do
      if o.id~=f.id and math.max(math.abs(o.x-x), math.abs(o.y-y))<=2 then v = v+set.officerRange end
    end
  end
  -- the team plan's place for this group (S5): in the quick score too, so the squares nearest it get the close look
  v = v+planPlace(c, f, x, y)
  -- a rough guess of the attack to come, for ranking: melee next to a hero, ranged within six spaces
  return v, near
end

local function posValue(c, f, x, y, attackAvail, o)
  local k = f.id..'@'..x..','..y..(attackAvail and '+' or '-')
  c.pos = c.pos or {}
  if c.pos[k] then return c.pos[k] end
  local v = quickValue(c, f, x, y)
  if attackAvail then v = v+bestAttackFrom(c, f, x, y, o) end
  v = v-exposureAt(c, f, x, y)
  c.pos[k] = v
  return v
end

-- The best of a list of destinations ({x=, y=, key=}): the quick score ranks them, the closest look goes to the best few.
local function rankMoves(c, f, list, attackAvail)
  local ranked = {}
  for _,d in ipairs(list) do
    local q, near = quickValue(c, f, d.x, d.y)
    local guess = q
    if attackAvail and f.unit.attack then
      if f.unit.attack.type=='melee' then guess = guess+(near<=1 and 8 or 0) else guess = guess+(near<=7 and 5 or 0) end
    end
    ranked[#ranked+1] = {d=d, g=guess}
  end
  table.sort(ranked, function(a, b) if a.g~=b.g then return a.g>b.g end return a.d.key<b.d.key end)
  local best, bestD = -math.huge, nil
  for i=1,math.min(#ranked, c.set.candidates) do
    local d = ranked[i].d
    local v = posValue(c, f, d.x, d.y, attackAvail)
    if v>best then best, bestD = v, d end
  end
  return best, bestD, ranked
end

local function bestMove(c, f, budget, attackAvail)
  local here = posValue(c, f, f.x, f.y, attackAvail)
  if budget<=0 then return here end
  local best = rankMoves(c, f, T.reachList(c.s, f.id, budget), attackAvail)
  return math.max(here, best)
end

-- Choices in an activation -------------------------------------------------------------------------------------
local function pick(scored)
  local best, choice = -math.huge, nil
  for _,e in ipairs(scored) do if e.v>best then best, choice = e.v, e.o end end
  return choice
end

local function groupUsed(s, f) local g = s.groups[f.group]; return g.used>=g.activations end

-- What the Officer's order would gain figure m: the best place it could move to, against staying where it is.
local function orderGain(c, m, attack)
  if m.conditions.stunned or E.isObject(m) then return -math.huge end
  local avail = not groupUsed(c.s, m)
  local here = posValue(c, m, m.x, m.y, avail)
  local best = bestMove(c, m, T.stat(m, 'speed'), avail)
  local gain = best-here
  if attack then
    local v = bestAttackFrom(c, m, m.x, m.y)
    gain = math.max(gain, v)
  end
  return gain
end

local function chooseAction(c, legal)
  local s, set = c.s, c.set
  local a = s.active
  local f = s.figures[a.figure]
  local speed = T.stat(f, 'speed')
  local tripod = T.ability(f, 'tripod')
  local mayAttackLater = not f.conditions.stunned and (not a.did.attack or T.attacksAgain(f)) and not tripod
  local scored = {}
  local afterAttack = nil
  local function after()
    if afterAttack then return afterAttack end
    local r = a.actions-1
    if tripod or f.conditions.stunned then afterAttack = posValue(c, f, f.x, f.y, false)
    elseif r>0 then
      afterAttack = bestMove(c, f, a.mp+speed*r, false)
      if T.attacksAgain(f) then afterAttack = math.max(afterAttack, posValue(c, f, f.x, f.y, true)) end
    else afterAttack = bestMove(c, f, a.mp, false) end
    return afterAttack
  end
  -- Each destination is scored once, whichever kind of move reaches it.
  local moves, spends = {}, {}
  for _,o in ipairs(legal) do
    if o.type=='move' then moves[#moves+1] = o elseif o.type=='spend' then spends[#spends+1] = o end
  end
  local function scoreMoves(list, avail, bias)
    if #list==0 then return end
    local dests = {}
    for _,o in ipairs(list) do local x, y = T.parsePos(o.to); dests[#dests+1] = {x=x, y=y, key=o.to, o=o} end
    local _, _, ranked = rankMoves(c, f, dests, avail)
    for i,r in ipairs(ranked) do
      local v = i<=set.candidates and posValue(c, f, r.d.x, r.d.y, avail) or r.g-1000
      scored[#scored+1] = {o=r.d.o, v=v+bias}
    end
  end
  scoreMoves(moves, a.actions-1>0 and mayAttackLater, 0)
  scoreMoves(spends, a.actions>0 and mayAttackLater, -0.05) -- ending beats a move to somewhere no better
  for _,o in ipairs(legal) do
    local v = nil
    if o.type=='attack' then
      local t = T.thing(s, o.target)
      local rem = o.with=='precise-strike' and o.remove or nil
      v = attackValue(c, f, t, T.distance(s, f.id, t.id, o.space) or 99, {remove=rem, pool=o.pool})+after()
    elseif o.type=='end' then
      v = posValue(c, f, f.x, f.y, false)-set.waste*a.actions
    elseif o.type=='special' then
      local ab = T.ability(f, o.ability)
      if ab and ab.effect=='order' then
        local m = s.figures[o.target]
        local gain = orderGain(c, m, o.ability=='executive-order')
        v = (gain>=set.orderGain) and (gain+bestMove(c, f, a.mp+(a.actions>1 and speed or 0), false)) or -500
      elseif o.to then
        local x, y = T.parsePos(o.to)
        v = posValue(c, f, x, y, true)
      else
        v = posValue(c, f, f.x, f.y, true)-1
      end
    elseif o.type=='recover' then
      v = posValue(c, f, f.x, f.y, a.actions>1)+(o.condition=='stunned' and set.stun or set.bleed)
    elseif o.type=='interact' then
      -- what the Empire's own ending wants interacted with (a mission action on a figure, or a token); nothing else
      local want = (c.view.goals or {}).interact or {}
      local tk = s.tokens[o.target]
      if want[o.target] or (tk and want[tk.kind]) then v = posValue(c, f, f.x, f.y, false)+50
      else v = -900 end
      local i = intentOf(c, f)
      if i and i.object~=nil and i.object==o.target then v = math.max(v, posValue(c, f, f.x, f.y, false))+steer(i, {type='interact', target=o.target}) end
    elseif o.type~='move' and o.type~='spend' then
      v = -1000
    end
    if v then scored[#scored+1] = {o=o, v=v} end
  end
  return pick(scored)
end

local function chooseActivate(c, legal)
  local s = c.s
  local scored = {}
  for _,o in ipairs(legal) do
    local f = s.figures[o.figure]
    local v = bestAttackFrom(c, f, f.x, f.y)+0.3*exposureAt(c, f, f.x, f.y)
    if T.ability(f, 'order') or T.ability(f, 'executive-order') then v = v+0.5 end
    scored[#scored+1] = {o=o, v=v}
  end
  return pick(scored)
end

-- Surges, rerolls, Cleave, the attack after a Charge or Pounce, the Officer's order, Self-Destruct -----------------
local function harmFor(c)
  return function(t, n)
    if n<=0 then return 0 end
    local left = E.left(t)
    if E.isObject(t) then return -(c.set.guard*1.5*math.min(n, left)/math.max(1, left)+(n>=left and c.set.guard*3 or 0)) end
    if t.side=='imperial' then
      local per = c.set.worth*worthOf(t)
      return -(per*math.min(n, left)/T.stat(t, 'health')+(n>=left and per or 0))
    end
    if T.isHero(t) then
      local finish = t.wounded and c.set.withdraw or c.set.wound
      if not t.wounded and c.unwounded==1 and c.view.goals.woundAll then finish = finish+c.set.lastHero end
      return c.set.damage*math.min(n, left)+(n>=left and finish or 0)
    end
    return c.set.damage*0.6*math.min(n, left)+(n>=left and c.set.wound*0.5 or 0)
  end
end

local function chooseSurges(c, legal)
  local set = c.set
  return E.bestSpend(c.s, legal, harmFor(c), function(out)
    local v, t = 0, out.target
    if t.alive and t.side=='rebel' and out.dealt<E.left(t) then
      if out.fx.stun and not t.conditions.stunned then v = v+set.stun end
      if out.fx.bleed and not t.conditions.bleeding then v = v+set.bleed end
      if out.fx.weaken and not t.conditions.weakened then v = v+set.bleed end
    end
    if out.fx.focus and not out.attacker.conditions.focused then v = v+set.focus end
    if out.fx.cleave>0 then v = v+set.damage*out.fx.cleave*0.8 end
    return v
  end)
end

local function chooseSelfDestruct(c, legal)
  local s, set = c.s, c.set
  local harm = harmFor(c)
  local red = E.outcomes({'red'}, true)
  local scored = {}
  for _,o in ipairs(legal) do
    if o.figure then
      local f = s.figures[o.figure]
      local v = -(set.worth*worthOf(f)*E.left(f)/T.stat(f, 'health'))
      if c.view.goals.roundLimit and s.round>=c.view.goals.roundLimit then v = 0 end
      local near = {}
      for _,id in ipairs(s.order) do
        local x = s.figures[id]
        if x.alive and x.id~=f.id and T.adjacent(s, id, f.id) then near[#near+1] = x end
      end
      for _,x in ipairs(E.objects(s)) do if T.adjacent(s, x.id, f.id) then near[#near+1] = x end end
      for _,x in ipairs(near) do
        for _,r in ipairs(red) do v = v+r.p*harm(x, r.d) end
      end
      scored[#scored+1] = {o=o, v=v}
    else
      scored[#scored+1] = {o=o, v=0}
    end
  end
  return pick(scored)
end

local function chooseOrdered(c, legal)
  local s = c.s
  local p = s.pending
  local m = s.figures[p.figure]
  local avail = not groupUsed(s, m)
  local scored = {}
  local dests = {}
  for _,o in ipairs(legal) do
    if o.to then local x, y = T.parsePos(o.to); dests[#dests+1] = {x=x, y=y, key=o.to, o=o}
    elseif o.target then scored[#scored+1] = {o=o, v=attackValue(c, m, T.thing(s, o.target), T.distance(s, m.id, o.target, o.space) or 99)+posValue(c, m, m.x, m.y, false)}
    else scored[#scored+1] = {o=o, v=posValue(c, m, m.x, m.y, avail)} end
  end
  local _, _, ranked = rankMoves(c, m, dests, avail)
  for i,r in ipairs(ranked) do
    scored[#scored+1] = {o=r.d.o, v=i<=c.set.candidates and posValue(c, m, r.d.x, r.d.y, avail) or r.g-1000}
  end
  return pick(scored)
end

local function chooseFollow(c, legal)
  local s = c.s
  local f = s.figures[s.pending.figure]
  local scored = {}
  for _,o in ipairs(legal) do
    if o.target then scored[#scored+1] = {o=o, v=attackValue(c, f, T.thing(s, o.target), T.distance(s, f.id, o.target, o.space) or 99)}
    else scored[#scored+1] = {o=o, v=0} end
  end
  return pick(scored)
end

local function chooseCleave(c, legal)
  local harm = harmFor(c)
  local scored = {}
  for _,o in ipairs(legal) do
    scored[#scored+1] = {o=o, v=o.target and harm(T.thing(c.s, o.target), c.s.pending.cleave) or 0}
  end
  return pick(scored)
end

function P.locked(s, view, legal)
  local out = {}
  for _,o in ipairs(legal) do
    if not (o.type=='interact' and view and view.locked and view.locked[o.target]) then out[#out+1] = o end
  end
  return out
end

function P.choose(s, tracker, view, settings)
  E.use('imperial')
  local set = settings or P.DEFAULTS
  local legal = (view and view.legal) or P.locked(s, view, T.legal(s))
  if #legal==0 then return nil end
  if #legal==1 then return legal[1] end
  local c = contextFor(s, view, set)
  local p = s.pending
  if p then
    if p.kind=='attack' then
      if p.stage=='rerolls' or p.stage=='defenceRerolls' then return E.chooseReroll(s, legal) end
      if p.stage=='surges' then return chooseSurges(c, legal) end
      if p.stage=='cleave' then return chooseCleave(c, legal) end
    elseif p.kind=='order' then return chooseOrdered(c, legal)
    elseif p.kind=='followAttack' then return chooseFollow(c, legal)
    elseif p.kind=='endOfRound' then return chooseSelfDestruct(c, legal) end
    return legal[1]
  end
  if not s.active or not s.active.figure then return chooseActivate(c, legal) end
  return chooseAction(c, legal) or legal[1]
end

-- Bigger choices: lettered questions -------------------------------------------------------------------------
local LETTERS = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'
local function letter(i) return LETTERS:sub(i, i) end

function P.answer(q, l)
  local default = nil
  for _,o in ipairs(q.options) do
    if o.letter==l then return o end
    if o.letter==q.answer then default = o end
  end
  return default
end

local function finish(q, options, bestIndex)
  for i,o in ipairs(options) do o.letter = letter(i) end
  q.options = options
  q.answer = letter(bestIndex or 1)
  return q
end

-- How well a deployment point (or square) at (x, y) places a new group: near enough the heroes to fight next round,
-- and close to the terminal under most threat.
local function placeValue(c, x, y)
  local k = key(x, y)
  local near = 99
  for _,h in ipairs(c.heroes) do near = math.min(near, E.spaces(c, x, y, h)) end
  local v = near>=99 and 0.3 or 0.8^math.max(0, near-c.set.reinforceNear)
  if c.mostUrgent then
    local d = E.countsFrom(c, c.mostUrgent)[k] or 99
    if d<=2 then v = v+0.3*c.urgency[c.mostUrgent.id] end
  end
  if c.doorway[k] then v = v+0.2 end
  return v
end

local function pointXY(s, id) local p = T.point(s, id); return p and p.x, p and p.y end

local function threatQuestion(c, ask)
  local s, set = c.s, c.set
  local candidates = {}
  for _,pid in ipairs(ask.points or c.view.points or {}) do
    local x, y = pointXY(s, pid)
    if x then
      local place = placeValue(c, x, y)
      for _,gid in ipairs(s.groupOrder) do
        local g = s.groups[gid]
        if g.side=='imperial' then
          local dead, alive, unit = 0, 0, nil
          for _,fid in ipairs(g.figures) do
            local f = s.figures[fid]
            unit = f.unit
            if f.alive then alive = alive+1 else dead = dead+1 end
          end
          if unit and not unit.object and dead>0 and alive>0 and unit.reinforce then
            candidates[#candidates+1] = {kind='reinforce', group=gid, point=pid, cost=unit.reinforce, max=dead,
              value=place*worthOf(s.figures[g.figures[1]])*1.1, text='Reinforce '..unit.name..' at the '..pid..' point ('..unit.reinforce..' threat)'}
          end
        end
      end
      for _,card in ipairs(ask.hand or (c.view.hidden or {}).hand or {}) do
        local u = T.UNITS[card.unit]
        if u and u.cost then
          candidates[#candidates+1] = {kind='deploy', card=card.card, unit=card.unit, point=pid, cost=u.cost, max=1,
            value=place*u.cost, text='Deploy '..u.name..' at the '..pid..' point ('..u.cost..' threat)'}
        end
      end
    end
  end
  -- The rules-based plan: the best value for threat, again and again, while threat lasts.
  local budget = math.max(0, (s.threat or 0)-set.holdThreat)
  local used, plan, texts = {}, {}, {}
  while true do
    local best, bestV = nil, nil
    for _,cand in ipairs(candidates) do
      local id = cand.kind=='reinforce' and cand.group or cand.card
      if cand.cost<=budget and (used[id] or 0)<cand.max then
        local v = cand.value/cand.cost
        if not best or v>bestV then best, bestV = cand, v end
      end
    end
    if not best then break end
    local id = best.kind=='reinforce' and best.group or best.card
    used[id] = (used[id] or 0)+1
    budget = budget-best.cost
    plan[#plan+1] = {kind=best.kind, group=best.group, card=best.card, unit=best.unit, point=best.point, cost=best.cost}
    texts[#texts+1] = best.text
  end
  local options = {}
  if #plan>0 then options[#options+1] = {id='plan', actions=plan, text=table.concat(texts, '; ')} end
  options[#options+1] = {id='hold', actions={}, text='Keep the threat for later'}
  local seen = {}
  table.sort(candidates, function(a, b) if a.value~=b.value then return a.value>b.value end return a.text<b.text end)
  for _,cand in ipairs(candidates) do
    if #options>=6 then break end
    if cand.cost<=(s.threat or 0) and not seen[cand.text] and not (#plan==1 and plan[1].point==cand.point and (plan[1].group or plan[1].card)==(cand.group or cand.card)) then
      seen[cand.text] = true
      options[#options+1] = {id='only-'..#options, actions={{kind=cand.kind, group=cand.group, card=cand.card, unit=cand.unit, point=cand.point, cost=cand.cost}}, text=cand.text}
    end
  end
  return finish({kind='threat', text='The status phase: how should the Empire spend its '..tostring(s.threat or 0)..' threat?'}, options, 1)
end

local function pointsQuestion(c, ask)
  local options, best, bestV = {}, 1, -math.huge
  for i,pid in ipairs(ask.points or {}) do
    local x, y = pointXY(c.s, pid)
    local v = x and placeValue(c, x, y) or -1
    options[i] = {id=pid, point=pid, text='Deploy '..tostring(ask.unit)..' at the '..pid..' point'}
    if v>bestV then best, bestV = i, v end
  end
  return finish({kind='deployPoint', text='Where should '..tostring(ask.unit)..' deploy?'}, options, best)
end

local function areaQuestion(c, ask)
  local ranked = {}
  for _,at in ipairs(ask.squares or {}) do
    local x, y = at:match('^(%d+),(%d+)$')
    x, y = tonumber(x), tonumber(y)
    local free = c.s.map.squares[at] and T.occupancy(c.s)[at]==nil
    if free then ranked[#ranked+1] = {at=at, v=placeValue(c, x, y)} end
  end
  table.sort(ranked, function(a, b) if a.v~=b.v then return a.v>b.v end return a.at<b.at end)
  local options = {}
  for i=1,math.min(5, #ranked) do options[i] = {id=ranked[i].at, square=ranked[i].at, text='Deploy '..tostring(ask.unit)..' around square '..ranked[i].at} end
  if #options==0 then options[1] = {id=(ask.squares or {})[1], square=(ask.squares or {})[1], text='Deploy as near as the rules allow'} end
  return finish({kind='deployArea', text='Where in '..tostring(ask.area or 'the area')..' should '..tostring(ask.unit)..' deploy?'}, options, 1)
end

-- A mission's choice for the Empire: each option's effects are weighed. Making terminals tougher is worth the health
-- added to each, by how threatened it is; shutting and locking a door is worth its health for the share of heroes it
-- shuts out of the terminals behind it.
local function chooseQuestion(c, ask)
  local s, set = c.s, c.set
  local options, best, bestV = {}, 1, -math.huge
  for i,opt in ipairs(ask.effect.options) do
    local v = 0
    local closes = nil
    for _,e in ipairs(opt.effects or {}) do
      if e.kind=='setHealth' then
        for _,o in ipairs(c.protect) do
          if c.view.objects[o.id] and c.view.objects[o.id].kind==e.target then
            v = v+set.objectHealth*math.max(0, e.health-T.stat(o, 'health'))*math.max(0.15, c.urgency[o.id])
          end
        end
      elseif e.kind=='closeDoor' then closes = e.door
      elseif e.kind=='activatePoint' then v = v+set.newPoint
      end
    end
    for _,e in ipairs(opt.effects or {}) do
      if e.kind=='attackable' and e.target==closes and s.doors[closes] then
        local was = s.doors[closes].open
        s.doors[closes].open = false
        local cutOff, behind = 0, 0
        for _,o in ipairs(c.protect) do
          local reach = 0
          for _,h in ipairs(c.heroes) do
            local walk = E.walk(s, T.squaresOf(h), false)
            local ok = false
            for _,sq in ipairs(T.squaresOf(o)) do for _,d in ipairs(T.DIRECTIONS) do if walk[key(sq[1]+d[1], sq[2]+d[2])] then ok = true end end end
            if not ok then reach = reach+1 end
          end
          if reach>0 then behind = behind+1 end
          cutOff = cutOff+reach
        end
        s.doors[closes].open = was
        local share = (#c.heroes>0 and #c.protect>0) and cutOff/(#c.heroes*#c.protect) or 0
        v = v+set.doorDelay*e.health*share*(behind>0 and 1 or 0)
      end
    end
    options[i] = {id=opt.id, text=opt.text, effects=opt.effects, value=v}
    if v>bestV then best, bestV = i, v end
  end
  return finish({kind='choose', text=ask.effect.text or 'The mission lets the Empire choose:'}, options, best)
end

local function stageQuestion(c, ask)
  local options, best, bestV = {}, 1, -math.huge
  for i,ch in ipairs(ask.choices or {}) do
    options[i] = {id=ch.id, text=ch.text or tostring(ch.id), choice=ch}
    local v = ch.value or 0
    if v>bestV then best, bestV = i, v end
  end
  return finish({kind='stage', text=ask.text or 'Between missions, the Empire chooses:'}, options, best)
end

-- What a stage choice is worth to the Empire when the campaign layer gives no value: class cards by their experience
-- cost, agenda cards by their influence cost (the dearer the stronger), finishing last.
function P.stageValue(ch)
  if ch.value then return ch.value end
  if ch.kind=='classCard' then return 20+(ch.cost or 0) end
  if ch.kind=='agenda' then return 10+(ch.cost or 0) end
  if ch.kind=='done' then return 0 end
  return 1
end

function P.question(s, tracker, view, ask, settings)
  E.use('imperial')
  if ask.kind=='stage' then
    -- Between missions there is no tactics state: the choices and their worth are all there is.
    local choices = {}
    for i,ch in ipairs(ask.choices or {}) do
      choices[i] = {id=ch.id, text=ch.text or ch.id, value=P.stageValue(ch), kind=ch.kind, card=ch.card, cost=ch.cost}
    end
    return stageQuestion(nil, {choices=choices, text=ask.text})
  end
  local c = contextFor(s, view, settings or P.DEFAULTS)
  if ask.kind=='threat' then
    return threatQuestion(c, ask)
  end
  if ask.kind=='deployPoint' then return pointsQuestion(c, ask) end
  if ask.kind=='deployArea' then return areaQuestion(c, ask) end
  if ask.kind=='choose' then return chooseQuestion(c, ask) end
  return stageQuestion(c, ask)
end

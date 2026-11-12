-- A scripted Rebel player for Imperial Assault, for tests and benchmarks only: Buddy never plays the Rebels at the
-- table. Pure Lua 5.2 with no Tabletop Simulator calls. It goes for the mission's objective (the objects the Rebels
-- must destroy, opening the doors in the way), focuses fire on what it can finish, and rests when strained.
--
-- IARebelBot.choose(s, tracker, view, settings) -> one of view.legal (or IATactics.legal(s))
-- IARebelBot.question(s, tracker, view, ask)     -> a lettered question with its answer, as IAImperial.question
--   (the Rebels take the first option of any mission choice that falls to them)
-- IARebelBot.answer(q, letter)                  -> the option
-- It reads only its own view: the Rebels' goals and secrets, never the Empire's reserves or unrevealed events.
IARebelBot = IARebelBot or {}
local R = IARebelBot
local T, E = IATactics, IAEval
local key = T.key

R.DEFAULTS = {
  objective = 8,     -- each point of damage to an objective
  destroy = 40,      -- destroying an objective
  damage = 2,        -- each point of damage to an Imperial figure, per threat it is worth over its health
  kill = 2,          -- defeating an Imperial figure, per threat it is worth
  blocker = 15,      -- more for defeating a figure standing in a doorway the heroes need
  approach = 2.5,    -- each space nearer an objective (or the door in front of it)
  door = 40,         -- opening a door with an objective behind it
  rest = 3,          -- resting, per strain recovered (and more for damage healed when badly hurt)
  strainCost = 1.5,  -- each strain spent on moving or abilities
  danger = 0.35,     -- how much the Imperial figures' expected attacks on the hero where it stands count
  wounded = 12,      -- a hero being wounded (or withdrawn), as the danger counts it
  guardKill = 6,     -- more for defeating a figure that guards an objective (it gives the objective a block)
  candidates = 8,    -- squares looked at closely for each move
}

local function contextFor(s, view, set)
  local c = E.context(s)
  c.view, c.set = view or IAView.bare(s, 'rebel'), set
  c.foes = E.living(s, 'imperial', false)
  c.targets = {}
  for _,id in ipairs((c.view.goals or {}).destroy or {}) do
    local o = s.figures[id]
    if o and o.alive then c.targets[#c.targets+1] = o end
  end
  -- A locked door the mission lets the Rebels attack is an objective too, while it stands.
  for _,o in ipairs(E.living(s, 'imperial', true)) do if o.unit.door then c.targets[#c.targets+1] = o end end
  -- The doors in the way, and the doorways an Imperial figure could block.
  c.doorway = {}
  c.closedDoors = {}
  for id,door in pairs(s.map.doors) do
    if not s.doors[id].open and s.allow[id]~=false then
      c.closedDoors[#c.closedDoors+1] = {id=id, door=door}
      for k in pairs(door.squares) do c.doorway[k] = true end
    end
  end
  return c
end

local function worth(f) return (f.unit.cost or 3)/(f.unit.figures or 1) end

local function attackValue(c, f, t, distance, o)
  local set = c.set
  if t.side==f.side then return -1 end
  local d = E.dealt(c.s, f, t, distance, o)
  local left = E.left(t)
  if E.isObject(t) then
    local isTarget = false
    for _,x in ipairs(c.targets) do if x.id==t.id then isTarget = true end end
    if not isTarget then return 0 end
    return E.expected(d, left, set.objective, set.destroy)
  end
  local w = worth(t)
  local finish = set.kill*w
  for k in pairs(c.doorway) do if k==key(t.x, t.y) then finish = finish+set.blocker end end
  for _,o in ipairs(c.targets) do
    if math.max(math.abs(o.x-t.x), math.abs(o.y-t.y))<=1 then finish = finish+set.guardKill break end
  end
  return E.expected(d, left, set.damage*w/T.stat(t, 'health'), finish)
end

local function bestAttackFrom(c, f, x, y, o)
  local best = 0
  for _,list in ipairs({c.targets, c.foes}) do
    for _,t in ipairs(list) do
      if E.canTarget(c, f, x, y, t) then
        local v = attackValue(c, f, t, E.spaces(c, x, y, t), o)
        if v>best then best = v end
      end
    end
  end
  return best
end

-- How far (x, y) is from working on the objective: spaces to the nearest objective (less the hero's useful range),
-- or, while a closed door stands in the way, to the nearest square beside that door.
local function goalDistance(c, f, x, y)
  local k = key(x, y)
  local ranged = f.unit.attack and f.unit.attack.type=='ranged'
  local range = ranged and 4 or (f.unit.attack and f.unit.attack.reach and 2 or 1)
  local best, gated = 99, false
  for _,o in ipairs(c.targets) do
    local d = E.countsFrom(c, o)[k]
    if d then best = math.min(best, math.max(0, d-range)) else gated = true end
  end
  -- An objective behind a shut door: the door is a goal too (one space more than standing beside it).
  if gated then
    for _,cd in ipairs(c.closedDoors) do
      if not cd.counts then
        local squares = {}
        for sq in pairs(cd.door.squares) do local sx, sy = T.parsePos(sq); squares[#squares+1] = {sx, sy} end
        cd.counts = E.counts(c.s, squares)
      end
      local d = cd.counts[k]
      if d then best = math.min(best, d+1) end
    end
  end
  return best
end

-- What the Imperial figures could do to the hero at (x, y) before it moves again: each one's expected attack, if it
-- could get one in (melee within its speed plus one, ranged in sight or close).
local function danger(c, f, x, y)
  local total = 0
  local left = E.left(f)
  for _,foe in ipairs(c.foes) do
    local w = foe.unit.attack
    if w then
      local spaces = E.spaces(c, x, y, foe)
      local speed = T.stat(foe, 'speed')
      local chance = 0
      if w.type=='melee' then chance = spaces<=speed+1+(w.reach and 1 or 0) and 1 or 0
      elseif spaces<=9 then chance = E.seenBy(c, f, x, y, foe) and 1 or (spaces<=speed+4 and 0.3 or 0) end
      if chance>0 then
        local d = E.dealt(c.s, foe, f, w.type=='melee' and 1 or math.max(1, spaces-(chance<1 and speed or 0)))
        total = total+chance*E.expected(d, left, 1, c.set.wounded)
      end
    end
  end
  return total*c.set.danger
end

local function posValue(c, f, x, y, attackAvail)
  local k = f.id..'@'..x..','..y..(attackAvail and '+' or '-')
  c.pos = c.pos or {}
  if c.pos[k] then return c.pos[k] end
  local v = -c.set.approach*goalDistance(c, f, x, y)-danger(c, f, x, y)
  if attackAvail then v = v+bestAttackFrom(c, f, x, y) end
  c.pos[k] = v
  return v
end

local function rank(c, f, dests, attackAvail)
  local ranked = {}
  for _,d in ipairs(dests) do ranked[#ranked+1] = {d=d, g=-goalDistance(c, f, d.x, d.y)} end
  table.sort(ranked, function(a, b) if a.g~=b.g then return a.g>b.g end return a.d.key<b.d.key end)
  local out = {}
  for i,r in ipairs(ranked) do
    out[#out+1] = {d=r.d, v=i<=c.set.candidates and posValue(c, f, r.d.x, r.d.y, attackAvail) or c.set.approach*r.g-1000}
  end
  return out
end

local function pick(scored)
  local best, choice = -math.huge, nil
  for _,e in ipairs(scored) do if e.v>best then best, choice = e.v, e.o end end
  return choice
end

local function chooseAction(c, legal)
  local s, set = c.s, c.set
  local a = s.active
  local f = s.figures[a.figure]
  local mayAttackLater = not f.conditions.stunned and (not a.did.attack or T.attacksAgain(f))
  local scored = {}
  local moves, spends = {}, {}
  for _,o in ipairs(legal) do
    if o.type=='move' or o.type=='spend' then
      local x, y = T.parsePos(o.to)
      local list = o.type=='move' and moves or spends
      list[#list+1] = {x=x, y=y, key=o.to, o=o}
    end
  end
  for _,r in ipairs(rank(c, f, moves, a.actions-1>0 and mayAttackLater)) do scored[#scored+1] = {o=r.d.o, v=r.v} end
  for _,r in ipairs(rank(c, f, spends, a.actions>0 and mayAttackLater)) do scored[#scored+1] = {o=r.d.o, v=r.v-0.05} end
  local here = posValue(c, f, f.x, f.y, false)
  for _,o in ipairs(legal) do
    local v
    if o.type=='attack' then
      local t = s.figures[o.target]
      v = attackValue(c, f, t, T.distance(s, f.id, t.id, o.space) or 99, {remove=o.remove})+here
      if o.with=='precise-strike' then v = v-2*set.strainCost end
      if a.actions>1 then v = v+0.5 end
    elseif o.type=='interact' then
      local closed = s.doors[o.target] and not s.doors[o.target].open
      v = here+(closed and (#c.targets>0 and set.door or 2) or -5)
    elseif o.type=='rest' then
      -- Resting recovers strain, then heals: worth more the more strained or hurt the hero is.
      local endurance, health = T.stat(f, 'endurance'), T.stat(f, 'health')
      local fromStrain = math.min(endurance, f.strain)
      local heal = math.min(endurance-fromStrain, f.damage)
      v = here+set.rest*(fromStrain*(f.strain>=endurance-1 and 1 or 0.3)+heal*2*f.damage/health)-set.rest*3
    elseif o.type=='strain' then
      local need = goalDistance(c, f, f.x, f.y)
      v = (need>a.mp and a.mp>0 and a.actions>0 and f.strain<T.stat(f, 'endurance')-2) and here+set.approach-set.strainCost or -50
    elseif o.type=='special' then
      local ab = T.ability(f, o.ability)
      if ab and ab.effect=='charge' then
        if o.to then
          local x, y = T.parsePos(o.to)
          v = posValue(c, f, x, y, true)-set.strainCost*(ab.strain or 0)
        else
          v = posValue(c, f, f.x, f.y, true)-set.strainCost*(ab.strain or 0)-1
        end
      else v = -10 end
    elseif o.type=='recover' then
      v = here+3
    elseif o.type=='end' then
      v = here-2*a.actions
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
    scored[#scored+1] = {o=o, v=bestAttackFrom(c, f, f.x, f.y)-goalDistance(c, f, f.x, f.y)}
  end
  return pick(scored)
end

local function harmFor(c)
  return function(t, n)
    if n<=0 then return 0 end
    local left = E.left(t)
    if t.side=='rebel' then return -(2*math.min(n, left)+(n>=left and 15 or 0)) end
    if E.isObject(t) then return c.set.objective*math.min(n, left)+(n>=left and c.set.destroy or 0) end
    local w = worth(t)
    return c.set.damage*w*math.min(n, left)/T.stat(t, 'health')+(n>=left and c.set.kill*w or 0)
  end
end

function R.choose(s, tracker, view, settings)
  local set = settings or R.DEFAULTS
  local legal = (view and view.legal) or T.legal(s)
  if #legal==0 then return nil end
  if #legal==1 then return legal[1] end
  local c = contextFor(s, view, set)
  local p = s.pending
  if p then
    if p.kind=='attack' then
      if p.stage=='rerolls' or p.stage=='defenceRerolls' then return E.chooseReroll(s, legal, set.strainCost*0.3) end
      if p.stage=='surges' then
        return E.bestSpend(s, legal, harmFor(c), function(out)
          return (out.fx.stun and 2 or 0)+(out.fx.focus and 1.5 or 0)
        end)
      end
      if p.stage=='cleave' then
        local harm, scored = harmFor(c), {}
        for _,o in ipairs(legal) do scored[#scored+1] = {o=o, v=o.target and harm(s.figures[o.target], p.cleave) or 0} end
        return pick(scored)
      end
    elseif p.kind=='followAttack' then
      local f = s.figures[p.figure]
      local scored = {}
      for _,o in ipairs(legal) do
        scored[#scored+1] = {o=o, v=o.target and attackValue(c, f, s.figures[o.target], T.distance(s, f.id, o.target, o.space) or 99) or 0}
      end
      return pick(scored)
    end
    return legal[#legal]
  end
  if not s.active or not s.active.figure then return chooseActivate(c, legal) end
  return chooseAction(c, legal) or legal[1]
end

function R.question(s, tracker, view, ask)
  local options = {}
  for i,o in ipairs((ask.effect and ask.effect.options) or ask.choices or {}) do
    options[i] = {id=o.id, text=o.text, effects=o.effects, letter=string.char(64+i)}
  end
  -- (the match lists choices best first, so the first is the scripted answer)
  return {kind=ask.kind, text='The Rebels choose', options=options, answer='A'}
end
R.answer = function(q, l) return IAImperial.answer(q, l) end

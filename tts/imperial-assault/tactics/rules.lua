-- Imperial Assault tactics: the state of a mission's fight, activations, attacks, conditions, rounds and the list of
-- legal actions. Pure Lua with no Tabletop Simulator calls, Lua 5.2 compatible. Load order: dice, units, map, sight,
-- rules (see files.json). Trust: drafted from memory of the Rules Reference Guide, in our own words; UNSURE marks our
-- choices, all listed in tts/imperial-assault/tactics/README.md.
--
-- The rules decide; a player only chooses. T.legal(s) lists every legal choice for whoever must choose now, each with
-- a key, and T.act(s, choice, opts) refuses anything that is not on that list. Dice come from opts.random(n), which
-- returns a whole number from 1 to n (math.random when left out), so tests and replays are repeatable.
--
-- Choices:
--   {type='activate', group=, figure=}     start a deployment group (or hero), or its next figure
--   {type='move', to=posKey}               action: gain movement points equal to speed and move
--   {type='spend', to=posKey}              spend movement points already gained (no action)
--   {type='strain'}                        heroes: suffer 1 strain for 1 movement point, twice an activation (no action)
--   {type='attack', target=id}             action, once an activation
--   {type='interact', target=doorId or pointId}   action: open a door, take a crate, or use a terminal or token
--   {type='rest'}                          heroes, action: recover strain equal to endurance, the rest heals damage
--   {type='recover', condition=}           action: discard stunned, bleeding or weakened
--   {type='special', ability=, target=}    a special action from the unit's card
-- Any action may be taken twice in an activation except attack (R5).
--   {type='surges', spend={i, j}}          after a roll: which surge abilities to use (indexes into T.surgeAbilities)
--   {type='ordered', to=posKey}            after an Imperial Officer's order: where the ordered figure moves (to may be nil)
--   {type='end'}                           end this figure's activation (any unspent movement points are lost)
-- Mission rules (when to deploy and reinforce, win conditions, briefings) belong to the mission script, which calls
-- T.deploy, T.reinforce and T.place, may pass opts.endOfRound(s, round) to T.act for the status phase's end-of-round
-- effects, and reads what happened in s.log: attacks, damage, wounded heroes, defeated figures, doors opened, crates
-- taken, terminals and tokens used, deployments, and the end and start of each round. Rule ids in comments (R1, M6,
-- G1 and so on) are those of tts/imperial-assault/rules-coverage.md.
IATactics = IATactics or {}
local T = IATactics
local key = T.key

local ACTIONS = 2
T.CONDITIONS = {
  stunned = 'Cannot attack and gains no movement points (UNSURE whether more is barred). An action discards it.',
  bleeding = 'After each action the figure suffers 1 strain (damage if it has no endurance left). An action discards it.',
  weakened = 'UNSURE: 1 fewer surge when attacking and 1 fewer block when defending. An action discards it.',
  focused = 'The next attack adds a green die, then it is discarded.',
  hidden = 'Attacks against it have 2 less accuracy; its own attacks gain 1 surge, and then it is discarded.',
}
local RECOVERABLE = {'bleeding', 'stunned', 'weakened'}

local function opposite(side) return side=='rebel' and 'imperial' or 'rebel' end
T.opposite = opposite
local function log(s, entry) entry.round = entry.round or s.round; s.log[#s.log+1] = entry end
function T.isHero(f) return f.unit.hero==true end
function T.stat(f, name)
  local u = f.unit
  if f.wounded and u.wounded and u.wounded[name]~=nil then return u.wounded[name] end
  return u[name]
end
local isHero, stat = T.isHero, T.stat

-- A deep copy of a state, sharing only the map and the unit tables, which never change.
function T.copy(s)
  local function c(v, k)
    if type(v)~='table' or k=='map' or k=='unit' then return v end
    local out = {}
    for kk,x in pairs(v) do out[kk] = c(x, kk) end
    return out
  end
  return c(s)
end

-- Setting up -----------------------------------------------------------------------------------------------------
-- o.map: a map definition or built map. o.groups: {{id=, side=, unit=name or table, activations=, figures={{id=, at={x,y},
-- w=, h=, damage=, strain=, conditions={...}, wounded=}}}}. o.figures: the same one figure at a time, with group= to put
-- several in one group (each figure is its own group otherwise). o.mode: 'campaign' (the Rebels always activate first)
-- or 'skirmish' (initiative passes each round). o.initiative: who activates first in round one. o.threat and
-- o.threatLevel: the threat track, raised by the threat level at the end of each round. o.allow: tokens Imperial figures
-- may interact with in a campaign ({['terminal-1']=true}), and doors locked to them ({['door-1']=false}); the mission script may change s.allow later.
function T.new(o)
  local s = {map=T.buildMap(o.map), round=o.round or 1, mode=o.mode or 'campaign', initiative=o.initiative or 'rebel',
    figures={}, order={}, groups={}, groupOrder={}, doors={}, tokens={}, tokenOrder={}, log={}, phase='activation',
    threat=o.threat, threatLevel=o.threatLevel, allow=o.allow or {}}
  for id,d in pairs(s.map.doors) do s.doors[id] = {open=d.open} end
  for _,t in ipairs(s.map.tokens) do
    s.tokens[t.id] = {id=t.id, kind=t.kind, colour=t.colour, x=t.x, y=t.y, active=true}; s.tokenOrder[#s.tokenOrder+1] = t.id
  end
  local groups, byId = {}, {}
  for _,g in ipairs(o.groups or {}) do groups[#groups+1] = g end
  for _,f in ipairs(o.figures or {}) do
    local gid = f.group or f.id
    local g = byId[gid]
    if not g then g = {id=gid, side=f.side, unit=f.unit, activations=f.activations, figures={}}; byId[gid] = g; groups[#groups+1] = g end
    g.figures[#g.figures+1] = f
  end
  for _,g in ipairs(groups) do T.addGroup(s, g) end
  s.turn = s.initiative
  if not T.hasReady(s, s.turn) then s.turn = opposite(s.turn) end
  local err = T.check(s)
  if err then error(err) end
  return s
end

-- Add a deployment group (or a hero) to the map, for setup or for a mission script deploying or reinforcing.
function T.addGroup(s, g)
  local u = type(g.unit)=='table' and g.unit or T.UNITS[g.unit]
  assert(u, 'unknown unit '..tostring(g.unit))
  assert(g.side=='imperial' or g.side=='rebel', 'a group is on the imperial or the rebel side')
  assert(g.id and not s.groups[g.id], 'each group needs its own id')
  local group = {id=g.id, side=g.side, figures={}, activations=g.activations or 1, used=g.used or 0}
  local size = u.size or {1, 1}
  for _,fd in ipairs(g.figures) do
    assert(fd.id and not s.figures[fd.id], 'each figure needs its own id')
    local f = {id=fd.id, group=g.id, side=g.side, unit=u, x=fd.at[1], y=fd.at[2], w=fd.w or size[1], h=fd.h or size[2],
      damage=fd.damage or 0, strain=fd.strain or 0, conditions={}, wounded=fd.wounded or false, alive=true}
    for _,c in ipairs(fd.conditions or {}) do assert(T.CONDITIONS[c], 'unknown condition '..tostring(c)); f.conditions[c] = true end
    s.figures[f.id] = f; s.order[#s.order+1] = f.id; group.figures[#group.figures+1] = f.id
  end
  s.groups[g.id] = group; s.groupOrder[#s.groupOrder+1] = g.id
  return group
end

local function livingIn(s, gid)
  local out = {}
  for _,id in ipairs(s.groups[gid].figures) do if s.figures[id].alive then out[#out+1] = id end end
  return out
end
-- Groups of one side that may activate now. A group with more than one activation a round (a hero in a two-hero
-- campaign) takes its second only once every other group of its side has had a first (Learn to Play).
function T.readyGroups(s, side)
  local out, live = {}, {}
  for _,gid in ipairs(s.groupOrder) do
    local g = s.groups[gid]
    if g.side==side and g.used<g.activations and #livingIn(s, gid)>0 then live[#live+1] = g end
  end
  for _,g in ipairs(live) do
    local waits = false
    for _,o in ipairs(live) do if o.used<g.used then waits = true end end
    if not waits then out[#out+1] = g.id end
  end
  return out
end
function T.hasReady(s, side) return #T.readyGroups(s, side)>0 end

-- Damage and strain ------------------------------------------------------------------------------------------------
-- A figure that suffers damage equal to its health is defeated, except a hero, who is wounded the first time (damage
-- cleared, the wounded side's stats from then on) and withdraws the second. UNSURE: whether a wounded hero keeps its
-- conditions (we keep them) and strain (we keep it, up to the wounded endurance).
function T.harm(s, f, n, cause)
  if n<=0 or not f.alive then return end
  f.damage = f.damage+n
  log(s, {event='damage', figure=f.id, amount=n, cause=cause})
  if f.damage>=stat(f, 'health') then
    if isHero(f) and not f.wounded then
      f.wounded = true; f.damage = 0; f.strain = math.min(f.strain, stat(f, 'endurance'))
      log(s, {event='wounded', figure=f.id})
    else
      f.alive = false; f.damage = stat(f, 'health')
      log(s, {event=isHero(f) and 'withdrawn' or 'defeated', figure=f.id})
    end
  end
end
-- Strain a hero cannot take (past its endurance) becomes damage; figures with no endurance take damage instead.
function T.sufferStrain(s, f, n, cause)
  if not f.alive or n<=0 then return end
  if isHero(f) then
    local take = math.min(n, stat(f, 'endurance')-f.strain)
    if take>0 then f.strain = f.strain+take; log(s, {event='strain', figure=f.id, amount=take, cause=cause}) end
    T.harm(s, f, n-take, cause)
  else
    T.harm(s, f, n, cause)
  end
end

-- Attacks -------------------------------------------------------------------------------------------------------
-- The surge abilities an attacker may spend surges on: its attack's own list, then, for heroes, recover 1 strain
-- (UNSURE that heroes always have this). Each may be used once an attack.
function T.surgeAbilities(f)
  local out = {}
  for _,sg in ipairs((f.unit.attack and f.unit.attack.surges) or {}) do out[#out+1] = sg end
  if isHero(f) then out[#out+1] = {cost=1, recover=1, general=true} end
  return out
end

-- May figure f use a second action to attack in the same activation? Heroes may (Learn to Play: only heroes can use
-- more than one action to attack); any other figure only with Assault (keywords.assault).
function T.attacksAgain(f)
  return isHero(f) or (f.unit.keywords and f.unit.keywords.assault) == true
end

-- Who figure id may attack: hostile figures in line of sight for a ranged attack; next to it for a melee attack, or
-- within 2 spaces and in sight with Reach (UNSURE that Reach needs sight). Accuracy is not checked here: a ranged
-- attack may be declared at any target in sight and misses when its accuracy falls short.
function T.targets(s, id)
  local f = s.figures[id]
  local w = f.unit.attack
  local out = {}
  if not w then return out end
  for _,tid in ipairs(s.order) do
    local t = s.figures[tid]
    if t.alive and t.side~=f.side then
      local ok
      if w.type=='melee' then
        ok = T.adjacent(s, id, tid)
        if not ok and w.reach then local d = T.distance(s, id, tid); ok = d~=nil and d<=2 and T.sight(s, id, tid) end
      else
        ok = T.sight(s, id, tid)
      end
      if ok and w.awkward and T.adjacent(s, id, tid) then ok = false end -- Awkward: no adjacent targets
      if ok then out[#out+1] = tid end
    end
  end
  return out
end

local function subsets(abilities, budget)
  local out = {}
  local chosen = {}
  local function walk(i, cost)
    if i>#abilities then
      local t = {}
      for j,v in ipairs(chosen) do t[j] = v end
      out[#out+1] = t
      return
    end
    walk(i+1, cost)
    local c = abilities[i].cost or 1
    if cost+c<=budget then chosen[#chosen+1] = i; walk(i+1, cost+c); chosen[#chosen] = nil end
  end
  walk(1, 0)
  return out
end

-- Steps of an attack, as we read the game:
-- 1. Declare the target (the action is spent). A focused attacker adds a green die and discards focused.
-- 2. Roll the attack pool and the target's defence dice (attack dice first, in pool order).
-- 3. A hidden attacker gains 1 surge (C2). Weakened: an attacker gets 1 fewer surge, a defender 1 fewer block (UNSURE).
-- 4. Each evade cancels one surge.
-- 5. The attacker chooses which surge abilities to use with the surges left (each ability once).
-- 6. A dodge, or a ranged attack whose accuracy is short of the spaces to the target, misses. A hidden target takes 2
--    off the attack's accuracy (C2), the same as asking 2 more. Melee attacks never check accuracy.
-- 7. Damage dealt = damage less block, where pierce ignores that much block. If at least 1 damage is dealt, the
--    target becomes stunned, bleeding or weakened as the surges say, and blast damages every other figure next to
--    the target (UNSURE: whether these need damage or only a hit). Focus and recovering strain apply on any hit.
-- 8. A hidden attacker discards hidden. Bleeding then strikes the attacker for the action.
local function resolveAttack(s, spend)
  local p = s.pending
  s.pending = nil
  local f, t = s.figures[p.attacker], s.figures[p.target]
  local w = f.unit.attack
  local abilities = T.surgeAbilities(f)
  local r = p.result
  local damage, accuracy, pierce = r.damage, r.accuracy+(w.accuracy or 0), w.pierce or 0
  local fx = {recover=0, heal=0, blast=0, bleed=w.bleed}
  for _,i in ipairs(spend) do
    local ab = abilities[i]
    damage = damage+(ab.damage or 0); accuracy = accuracy+(ab.accuracy or 0); pierce = pierce+(ab.pierce or 0)
    fx.recover = fx.recover+(ab.recover or 0); fx.heal = fx.heal+(ab.heal or 0); fx.blast = math.max(fx.blast, ab.blast or 0)
    for _,c in ipairs({'stun', 'bleed', 'weaken', 'focus'}) do if ab[c] then fx[c] = true end end
  end
  local needed = p.melee and 0 or (p.distance or math.huge)+(p.hidden and 2 or 0)
  local missed = r.dodge>0 or (not p.melee and accuracy<needed)
  local dealt = missed and 0 or math.max(0, damage-math.max(0, r.block-pierce))
  log(s, {event='attack', attacker=f.id, target=t.id, attack=p.rolls.attack, defence=p.rolls.defence, spend=spend,
    damage=damage, block=r.block, pierce=pierce, accuracy=accuracy, needed=needed, missed=missed, dealt=dealt})
  if not missed then
    T.harm(s, t, dealt, 'attack')
    if dealt>0 then
      if t.alive then
        if fx.stun then t.conditions.stunned = true end
        if fx.bleed then t.conditions.bleeding = true end
        if fx.weaken then t.conditions.weakened = true end
      end
      if fx.blast>0 then
        local near = {}
        for _,id in ipairs(s.order) do
          local o = s.figures[id]
          if o.alive and id~=t.id and T.adjacent(s, id, t.id) then near[#near+1] = o end
        end
        for _,o in ipairs(near) do T.harm(s, o, fx.blast, 'blast') end
      end
    end
    if fx.focus and f.alive then f.conditions.focused = true end
    if fx.recover>0 and isHero(f) then f.strain = math.max(0, f.strain-fx.recover) end
    if fx.heal>0 and f.alive then f.damage = math.max(0, f.damage-fx.heal) end
  end
  f.conditions.hidden = nil
  return f
end

local function declareAttack(s, f, t, random)
  local w = f.unit.attack
  local pool = {}
  for i,c in ipairs(w.dice) do pool[i] = c end
  if f.conditions.focused then pool[#pool+1] = 'green'; f.conditions.focused = nil end
  local attackRoll = T.rollPool(pool, random)
  local defenceRoll = T.rollPool(t.unit.defence, random)
  local atk, def = T.totals(attackRoll), T.totals(defenceRoll)
  local r = {damage=atk.damage, surge=atk.surge, accuracy=atk.accuracy, block=def.block+(t.unit.block or 0), evade=def.evade, dodge=def.dodge}
  if f.conditions.hidden then r.surge = r.surge+1 end
  if f.conditions.weakened then r.surge = math.max(0, r.surge-1) end
  if t.conditions.weakened then r.block = math.max(0, r.block-1) end
  r.surge = math.max(0, r.surge-r.evade)
  s.pending = {kind='surges', attacker=f.id, target=t.id, melee=w.type=='melee', distance=T.distance(s, f.id, t.id),
    hidden=t.conditions.hidden==true, rolls={attack=attackRoll, defence=defenceRoll}, result=r}
end

-- Activations ------------------------------------------------------------------------------------------------------
local endFigure

-- The status phase (R7), in the Learn to Play's order: threat rises by the threat level, every card is readied, then
-- the mission script's opts.endOfRound runs for the deploy and reinforce step and the end-of-round effects (groups
-- deployed then are ready for the next round), then the round counter goes up and the side with initiative starts.
local currentOpts = {}
local function statusPhase(s)
  s.phase = 'status'
  log(s, {event='roundEnd', round=s.round})
  if s.threatLevel then s.threat = (s.threat or 0)+s.threatLevel end
  for _,gid in ipairs(s.groupOrder) do s.groups[gid].used = 0 end
  if currentOpts.endOfRound then currentOpts.endOfRound(s, s.round) end
  s.phase = 'activation'
  s.round = s.round+1
  if s.mode=='skirmish' then s.initiative = opposite(s.initiative) end
  s.turn = s.initiative
  if not T.hasReady(s, s.turn) then s.turn = opposite(s.turn) end
  log(s, {event='roundStart', round=s.round})
end

-- After a group finishes, the other side activates next if it can; if it cannot, the same side carries on; when
-- neither side has a ready group, the round ends (readying every group) and the side with initiative starts.
local function nextTurn(s)
  local other = opposite(s.turn)
  if T.hasReady(s, other) then s.turn = other
  elseif not T.hasReady(s, s.turn) then
    if T.hasReady(s, 'rebel') or T.hasReady(s, 'imperial') then return end
    local anyone = false
    for _,gid in ipairs(s.groupOrder) do if #livingIn(s, gid)>0 then anyone = true end end
    if anyone then statusPhase(s) else s.stalled = true end
  end
end

endFigure = function(s)
  local a = s.active
  log(s, {event='activationEnd', figure=a.figure})
  a.figure = nil; a.mp = 0; a.actions = 0
  local left = {}
  for _,id in ipairs(a.remaining) do if s.figures[id].alive then left[#left+1] = id end end
  a.remaining = left
  if #left==0 then
    s.active = nil
    nextTurn(s)
  end
end

local function afterAction(s, f)
  if f.alive and f.conditions.bleeding then T.sufferStrain(s, f, 1, 'bleeding') end
  local a = s.active
  if a and a.figure==f.id and (not f.alive or (a.actions==0 and a.mp==0)) then endFigure(s) end
end

local function startFigure(s, gid, fid)
  if not s.active then
    -- The card is exhausted as the group starts (R3); its figures then activate one after another.
    s.active = {group=gid, remaining=livingIn(s, gid)}
    s.groups[gid].used = s.groups[gid].used+1
    log(s, {event='groupActivated', group=gid})
  end
  local a = s.active
  for i,id in ipairs(a.remaining) do if id==fid then table.remove(a.remaining, i) break end end
  a.figure, a.actions, a.mp, a.did, a.strainMP = fid, ACTIONS, 0, {}, 0
  log(s, {event='activated', figure=fid})
end

local function moveTo(f, dest) f.x, f.y, f.w, f.h = dest.x, dest.y, dest.w, dest.h end

-- Legal choices --------------------------------------------------------------------------------------------------
function T.actionKey(a)
  local spend = ''
  if a.spend then
    local t = {}
    for i,v in ipairs(a.spend) do t[i] = v end
    table.sort(t)
    spend = table.concat(t, '+')
  end
  return table.concat({a.type or '', a.group or '', a.figure or '', a.to or '', a.target or '', a.condition or '', a.ability or '', spend}, '|')
end

-- Who may interact with what (I4): Rebel figures with anything; Imperial figures in a skirmish with anything, and in a
-- campaign with doors (Learn to Play: any figure may open a door) unless the mission locks one to them
-- (s.allow[id] = false), and with tokens only where the mission allows (s.allow[id] = true). UNSURE: the skirmish
-- half. Crates are taken by heroes (I2, Learn to Play), and by other figures only where the mission allows.
local function mayInteract(s, f, id, kind)
  if s.allow[id]==true then return true end
  if kind=='crate' then return T.isHero(f) end
  if f.side=='rebel' or s.mode=='skirmish' then return true end
  return kind=='door' and s.allow[id]~=false
end
local function nextToSquare(s, f, x, y)
  for _,sq in ipairs(T.squaresOf(f)) do
    local dx, dy = x-sq[1], y-sq[2]
    if dx==0 and dy==0 then return true end
    if math.abs(dx)<=1 and math.abs(dy)<=1 and T.canStep(s, sq[1], sq[2], dx, dy, 'sight') then return true end
  end
  return false
end

-- The choices of one type (or every type when want is nil) open to whoever must choose now.
function T.options(s, want)
  local out = {}
  local function wants(t) return want==nil or want==t end
  local function add(o) if wants(o.type) then o.key = T.actionKey(o); out[#out+1] = o end end
  if s.stalled then return out end
  local p = s.pending
  if p then
    if p.kind=='surges' and wants('surges') then
      for _,sp in ipairs(subsets(T.surgeAbilities(s.figures[p.attacker]), p.result.surge)) do add({type='surges', spend=sp}) end
    elseif p.kind=='order' and wants('ordered') then
      for _,d in ipairs(T.reachList(s, p.figure, p.mp)) do add({type='ordered', to=d.key}) end
      add({type='ordered'})
    end
    return out
  end
  local a = s.active
  if not a then
    if wants('activate') then
      for _,gid in ipairs(T.readyGroups(s, s.turn)) do
        for _,fid in ipairs(livingIn(s, gid)) do add({type='activate', group=gid, figure=fid}) end
      end
    end
    return out
  end
  if not a.figure then
    if wants('activate') then
      for _,fid in ipairs(a.remaining) do if s.figures[fid].alive then add({type='activate', group=a.group, figure=fid}) end end
    end
    return out
  end
  local f = s.figures[a.figure]
  local stunned = f.conditions.stunned
  if a.actions>0 then
    if wants('move') and not stunned then
      for _,d in ipairs(T.reachList(s, f.id, a.mp+stat(f, 'speed'))) do add({type='move', to=d.key}) end
    end
    if wants('attack') and not stunned and (not a.did.attack or T.attacksAgain(f)) then
      for _,tid in ipairs(T.targets(s, f.id)) do add({type='attack', target=tid}) end
    end
    if wants('interact') then
      local doorIds = {}
      for id in pairs(s.map.doors) do doorIds[#doorIds+1] = id end
      table.sort(doorIds)
      for _,id in ipairs(doorIds) do
        local door = s.map.doors[id]
        if not s.doors[id].open and mayInteract(s, f, id, 'door') then
          local beside = false
          for _,sq in ipairs(T.squaresOf(f)) do if door.squares[key(sq[1], sq[2])] then beside = true end end
          if beside then add({type='interact', target=id}) end
        end
      end
      for _,id in ipairs(s.tokenOrder) do
        local t = s.tokens[id]
        if t.active and mayInteract(s, f, id, t.kind) and nextToSquare(s, f, t.x, t.y) then add({type='interact', target=id}) end
      end
    end
    if wants('rest') and isHero(f) then add({type='rest'}) end
    if wants('recover') then for _,c in ipairs(RECOVERABLE) do if f.conditions[c] then add({type='recover', condition=c}) end end end
    if wants('special') then
      for _,ab in ipairs(f.unit.abilities or {}) do
        if ab.action and ab.implemented then
          if ab.effect=='order' then
            for _,id in ipairs(s.order) do
              local o = s.figures[id]
              if o.alive and id~=f.id and o.side==f.side then
                local d = T.distance(s, f.id, id)
                if d and d<=(ab.range or 2) then add({type='special', ability=ab.id, target=id}) end
              end
            end
          end
        end
      end
    end
  end
  if wants('strain') and isHero(f) and not stunned and a.strainMP<2 and f.strain<stat(f, 'endurance') then add({type='strain'}) end
  if wants('spend') and a.mp>0 and not stunned then
    for _,d in ipairs(T.reachList(s, f.id, a.mp)) do add({type='spend', to=d.key}) end
  end
  add({type='end'})
  return out
end

function T.legal(s) return T.options(s, nil) end

-- Doing it ---------------------------------------------------------------------------------------------------------
local APPLY = {}
APPLY.activate = function(s, o) startFigure(s, o.group, o.figure) end
APPLY.move = function(s, o)
  local a = s.active
  local f = s.figures[a.figure]
  a.actions = a.actions-1
  a.mp = a.mp+stat(f, 'speed')
  local dest = T.reach(s, f.id, a.mp)[o.to]
  a.mp = a.mp-dest.cost
  moveTo(f, dest)
  log(s, {event='move', figure=f.id, to=o.to, cost=dest.cost})
  afterAction(s, f)
end
APPLY.spend = function(s, o)
  local a = s.active
  local f = s.figures[a.figure]
  local dest = T.reach(s, f.id, a.mp)[o.to]
  a.mp = a.mp-dest.cost
  moveTo(f, dest)
  log(s, {event='move', figure=f.id, to=o.to, cost=dest.cost})
  if a.actions==0 and a.mp==0 then endFigure(s) end
end
APPLY.strain = function(s)
  local a = s.active
  local f = s.figures[a.figure]
  T.sufferStrain(s, f, 1, 'movement')
  a.mp = a.mp+1; a.strainMP = a.strainMP+1
end
APPLY.attack = function(s, o, random)
  local a = s.active
  local f, t = s.figures[a.figure], s.figures[o.target]
  a.actions = a.actions-1; a.did.attack = true
  declareAttack(s, f, t, random)
  local p = s.pending
  if p.result.surge==0 or #T.surgeAbilities(f)==0 then afterAction(s, resolveAttack(s, {})) end
end
APPLY.surges = function(s, o) afterAction(s, resolveAttack(s, o.spend)) end
APPLY.interact = function(s, o)
  local a = s.active
  local f = s.figures[a.figure]
  a.actions = a.actions-1
  if s.doors[o.target] then
    s.doors[o.target].open = true
    log(s, {event='doorOpened', door=o.target, figure=f.id})
  else
    local token = s.tokens[o.target]
    if token.kind=='crate' then token.active = false end -- taken; the supply card is the campaign's business
    log(s, {event='interact', token=o.target, kind=token.kind, figure=f.id})
  end
  afterAction(s, f)
end
APPLY.rest = function(s)
  local a = s.active
  local f = s.figures[a.figure]
  a.actions = a.actions-1
  local recover = stat(f, 'endurance')
  local fromStrain = math.min(recover, f.strain)
  f.strain = f.strain-fromStrain
  f.damage = math.max(0, f.damage-(recover-fromStrain))
  log(s, {event='rest', figure=f.id})
  afterAction(s, f)
end
APPLY.recover = function(s, o)
  local a = s.active
  local f = s.figures[a.figure]
  a.actions = a.actions-1
  f.conditions[o.condition] = nil
  log(s, {event='recover', figure=f.id, condition=o.condition})
  afterAction(s, f)
end
APPLY.special = function(s, o)
  local a = s.active
  local f = s.figures[a.figure]
  a.actions = a.actions-1
  log(s, {event='special', figure=f.id, ability=o.ability, target=o.target})
  -- Order: the chosen figure gains movement points equal to its speed and moves at once (UNSURE of the card's wording).
  s.pending = {kind='order', by=f.id, figure=o.target, mp=stat(s.figures[o.target], 'speed')}
end
APPLY.ordered = function(s, o)
  local p = s.pending
  s.pending = nil
  if o.to then
    local m = s.figures[p.figure]
    local dest = T.reach(s, m.id, p.mp)[o.to]
    moveTo(m, dest)
    log(s, {event='move', figure=m.id, to=o.to, cost=dest.cost, ordered=true})
  end
  afterAction(s, s.figures[p.by])
end
APPLY['end'] = function(s) endFigure(s) end

-- Make a choice. Returns true, or false and the reason it was refused.
function T.act(s, choice, opts)
  if type(choice)~='table' or type(choice.type)~='string' then return false, 'no choice given' end
  if not APPLY[choice.type] then return false, 'unknown choice '..choice.type end
  local k = T.actionKey(choice)
  local chosen
  for _,o in ipairs(T.options(s, choice.type)) do if o.key==k then chosen = o break end end
  if not chosen then return false, 'not a legal choice now: '..k end
  currentOpts = opts or {}
  APPLY[chosen.type](s, chosen, currentOpts.random or math.random)
  currentOpts = {}
  return true
end

-- Simple outcome for tests and the mission layer: the side left with figures, or nil while both have some.
function T.lastSide(s)
  local alive = {rebel=false, imperial=false}
  for _,id in ipairs(s.order) do if s.figures[id].alive then alive[s.figures[id].side] = true end end
  if alive.rebel and not alive.imperial then return 'rebel' end
  if alive.imperial and not alive.rebel then return 'imperial' end
  return nil
end

-- Placing, deploying and reinforcing --------------------------------------------------------------------------------
-- Can figure f (nil for a figure not yet on the map) stand at (x, y) with footprint w by h? Every square on the map,
-- enterable, and free of other figures.
local function fits(s, f, x, y, w, h, occ)
  for _,sq in ipairs(T.footprint(x, y, w, h)) do
    local k = key(sq[1], sq[2])
    local here = s.map.squares[k]
    if not here or here.terrain=='blocking' or here.terrain=='impassable' then return false end
    if occ[k] and occ[k]~=(f and f.id) then return false end
  end
  return true
end

-- Place a figure (M11): not a move, so no costs and no path, but the squares must be free and enterable.
function T.place(s, id, x, y, w, h)
  local f = s.figures[id]
  if not f or not f.alive then return false, 'no such figure on the map' end
  w, h = w or f.w, h or f.h
  if not fits(s, f, x, y, w, h, T.occupancy(s)) then return false, 'that square is not free' end
  f.x, f.y, f.w, f.h = x, y, w, h
  log(s, {event='placed', figure=id, to=T.posKey(x, y, w, h)})
  return true
end

-- The free positions nearest a square, counted as spaces are counted (D2): nearest first, then north to south and
-- west to east. taken lists positions already promised to other figures.
local function nearest(s, x, y, w, h, taken)
  local occ = T.occupancy(s)
  for _,p in ipairs(taken or {}) do for _,sq in ipairs(T.footprint(p.x, p.y, w, h)) do occ[key(sq[1], sq[2])] = 'taken' end end
  local prep = T.prepared(s).count
  local dist, queue, head = {[key(x, y)]=0}, {{x, y}}, 1
  while head<=#queue do
    local sq = queue[head]; head = head+1
    local k = key(sq[1], sq[2])
    local row = prep[k]
    for i,d in ipairs(T.DIRECTIONS) do
      local nx, ny = sq[1]+d[1], sq[2]+d[2]
      local nk = key(nx, ny)
      if row and row[i] and dist[nk]==nil then dist[nk] = dist[k]+1; queue[#queue+1] = {nx, ny} end
    end
  end
  local spots = {}
  for k,d in pairs(dist) do
    local sx, sy = T.parsePos(k)
    if fits(s, nil, sx, sy, w, h, occ) then spots[#spots+1] = {x=sx, y=sy, d=d} end
  end
  table.sort(spots, function(a, b) if a.d~=b.d then return a.d<b.d elseif a.y~=b.y then return a.y<b.y end return a.x<b.x end)
  return spots
end

local function pointAt(s, spec)
  if spec.point then
    local p = T.point(s, spec.point)
    if not p then return nil, 'no point '..spec.point end
    return {p.x, p.y}
  end
  if spec.at then return spec.at end
  return nil, 'where?'
end

-- Deploy a group (D1, D2, D5): spec = {id=, unit=, side='imperial', point=pointId or at={x,y}, figures=n or {ids},
-- pay=true to spend the unit's deployment cost in threat}. Each figure goes on the free square nearest the point. A
-- group deployed during the activation phase cannot activate until the next round; one deployed in the status phase
-- (in opts.endOfRound) is ready for the next round (UNSURE of the exact timing allowed). spec.ready=true is for setting
-- up a mission before the first activation: the group may activate in round 1. Returns the group, or nil and why,
-- changing nothing.
function T.deploy(s, spec)
  local u = type(spec.unit)=='table' and spec.unit or T.UNITS[spec.unit]
  if not u then return nil, 'unknown unit '..tostring(spec.unit) end
  if s.groups[spec.id] then return nil, 'a group with that id is already on the map' end
  local at, why = pointAt(s, spec)
  if not at then return nil, why end
  local ids = spec.figures
  if type(ids)~='table' then
    ids = {}
    for i=1,(spec.figures or u.figures or 1) do ids[i] = spec.id..'-'..i end
  end
  if spec.pay and (s.threat or 0)<(u.cost or 0) then return nil, 'not enough threat' end
  local size = u.size or {1, 1}
  local figures, taken = {}, {}
  for i,id in ipairs(ids) do
    local spot = nearest(s, at[1], at[2], size[1], size[2], taken)[1]
    if not spot then return nil, 'no room near '..key(at[1], at[2]) end
    taken[#taken+1] = spot
    figures[i] = {id=id, at={spot.x, spot.y}}
  end
  if spec.pay then s.threat = s.threat-(u.cost or 0) end
  local g = T.addGroup(s, {id=spec.id, side=spec.side or 'imperial', unit=u, activations=spec.activations, figures=figures})
  if s.phase=='activation' and not spec.ready then g.used = g.activations end
  log(s, {event='deployed', group=spec.id, figures=ids, cost=spec.pay and (u.cost or 0) or 0})
  return g
end

-- Reinforce a group (D3, D4): one of its defeated figures comes back, whole and with no conditions, on the free square
-- nearest opts.point or opts.at; opts.pay spends the unit's reinforcement cost. A group never grows past its starting
-- size, so a group with nobody defeated cannot be reinforced. Returns the figure's id, or nil and why.
function T.reinforce(s, gid, opts)
  opts = opts or {}
  local g = s.groups[gid]
  if not g then return nil, 'no such group' end
  local back
  for _,id in ipairs(g.figures) do if not s.figures[id].alive then back = s.figures[id] break end end
  if not back then return nil, 'the group is at full strength' end
  if #livingIn(s, gid)==0 then return nil, 'nobody is left in the group: its card is back in the hand (deploy it again)' end
  local at, why = pointAt(s, opts)
  if not at then return nil, why end
  if opts.pay and (s.threat or 0)<(back.unit.reinforce or 0) then return nil, 'not enough threat' end
  local spot = nearest(s, at[1], at[2], back.w, back.h)[1]
  if not spot then return nil, 'no room' end
  if opts.pay then s.threat = s.threat-(back.unit.reinforce or 0) end
  back.alive, back.damage, back.strain, back.conditions, back.x, back.y = true, 0, 0, {}, spot.x, spot.y
  log(s, {event='reinforced', group=gid, figure=back.id})
  return back.id
end

-- Every hero wounded or withdrawn (H6): in a campaign the Rebels lose then, unless the mission says otherwise.
function T.heroesDown(s)
  local any = false
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if isHero(f) then any = true; if f.alive and not f.wounded then return false end end
  end
  return any
end

-- Checking a state ---------------------------------------------------------------------------------------------------
-- Returns nil for a legal state, or what is wrong with it.
function T.check(s)
  local seen = {}
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if f.alive then
      for _,sq in ipairs(T.squaresOf(f)) do
        local k = key(sq[1], sq[2])
        local here = s.map.squares[k]
        if not here then return id..' stands off the map at '..k end
        if here.terrain=='blocking' or here.terrain=='impassable' then return id..' stands on '..here.terrain..' terrain at '..k end
        if seen[k] then return id..' shares '..k..' with '..seen[k] end
        seen[k] = id
      end
      if f.damage<0 or f.damage>=stat(f, 'health') then return id..' has impossible damage '..f.damage end
      if isHero(f) then
        if f.strain<0 or f.strain>stat(f, 'endurance') then return id..' has impossible strain '..f.strain end
      elseif f.strain~=0 then return id..' has strain but no endurance' end
      for c in pairs(f.conditions) do if not T.CONDITIONS[c] then return id..' has unknown condition '..tostring(c) end end
    end
  end
  for _,gid in ipairs(s.groupOrder) do
    local g = s.groups[gid]
    if g.used<0 or g.used>g.activations then return 'group '..gid..' has used '..g.used..' of '..g.activations end
  end
  local a = s.active
  if a then
    local g = s.groups[a.group]
    if g.used<1 then return 'group '..a.group..' is active but its card is not exhausted' end
    if g.side~=s.turn then return 'group '..a.group..' is active on the wrong side' end
    if a.figure then
      local f = s.figures[a.figure]
      if not f or not f.alive then return 'the active figure is not on the map' end
      if f.group~=a.group then return 'the active figure is not in the active group' end
      if a.actions<0 or a.actions>ACTIONS then return 'impossible actions left '..a.actions end
      if a.mp<0 then return 'negative movement points' end
      if a.strainMP<0 or a.strainMP>2 then return 'too much strain for movement' end
    end
  elseif s.pending then return 'a choice is pending with no one active'
  end
  if s.round<1 then return 'impossible round' end
  return nil
end

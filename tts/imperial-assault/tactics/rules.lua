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
  stunned = 'Cannot attack, nor leave its square of its own accord. An action discards it.',
  bleeding = 'In its own activation, after each action but the one that discards it, the figure suffers 1 strain (damage if it has no endurance left). Discarding it is a special action.',
  weakened = '1 fewer surge when attacking and 1 fewer evade when defending. Discarded at the end of its own activation.',
  focused = 'The next attack adds a green die, then it is discarded.',
  hidden = 'Attacks against it have 2 less accuracy; its own attacks gain 1 surge, and then it is discarded.',
}
local RECOVERABLE = {'bleeding', 'stunned'}
-- Discards that are special actions, so once an activation: Bleeding's, by its card (Stunned's card isn't read yet).
local SPECIAL_DISCARD = {bleeding=true}

local function opposite(side) return side=='rebel' and 'imperial' or 'rebel' end
T.opposite = opposite
local function log(s, entry) entry.round = entry.round or s.round; s.log[#s.log+1] = entry end
function T.isHero(f) return f.unit.hero==true end
function T.stat(f, name)
  local u = f.unit
  local v = u[name]
  if f.wounded and u.wounded and u.wounded[name]~=nil then v = u.wounded[name] end
  if v~=nil and f.mods and f.mods[name] then v = v+f.mods[name] end
  return v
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
-- may interact with in a campaign ({['terminal-1']=true}), doors locked to everyone ({['door-1']=false}), and rules for one
-- side only ({['door-1']={imperial=false}}); the mission script may change s.allow later.
function T.new(o)
  local s = {map=T.buildMap(o.map), round=o.round or 1, mode=o.mode or 'campaign', initiative=o.initiative or 'rebel',
    figures={}, order={}, groups={}, groupOrder={}, doors={}, tokens={}, tokenOrder={}, objects={}, objectOrder={}, log={}, phase='activation',
    threat=o.threat, threatLevel=o.threatLevel, allow=o.allow or {}, imperialCards={}, attachments=o.attachments or {}, cardTokens={},
    incapacitation={}, actsAfter={}, tests={}}
  for _,c in ipairs(o.imperialCards or {}) do s.imperialCards[c] = true end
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
  assert(g.side=='imperial' or g.side=='rebel' or g.side=='neutral', 'a group is on the imperial or the rebel side, or neutral')
  assert(g.id and not s.groups[g.id], 'each group needs its own id')
  -- Legendary (each hero of a two-hero game): a second activation token every mission.
  local legendary = false
  for _,c in ipairs(g.cards or {}) do if c=='legendary' then legendary = true end end
  for _,fd in ipairs(g.figures) do for _,c in ipairs(fd.cards or {}) do if c=='legendary' then legendary = true end end end
  local group = {id=g.id, side=g.side, figures={}, activations=g.activations or (legendary and 2) or 1, used=g.used or 0}
  local size = u.size or {1, 1}
  for _,fd in ipairs(g.figures) do
    assert(fd.id and not s.figures[fd.id], 'each figure needs its own id')
    local f = {id=fd.id, group=g.id, side=g.side, unit=u, x=fd.at[1], y=fd.at[2], w=fd.w or size[1], h=fd.h or size[2],
      damage=fd.damage or 0, strain=fd.strain or 0, conditions={}, wounded=fd.wounded or false, alive=true}
    -- Class cards: the hero's own (cards=), and the Imperial attachments on this deployment card.
    local cards = fd.cards or g.cards
    if cards then f.cards = {} for _,c in ipairs(cards) do f.cards[c] = true end end
    T.cardSetup(s, f)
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
    if g.side==side and g.used<g.activations and #livingIn(s, gid)>0 and not T.actsAfterRule(s, g) then live[#live+1] = g end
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
  if n<=0 or not f.alive or f.incapacitated then return end
  if f.object then
    -- An object's damage (Attacking Objects): destroyed at its health, and removed; a destroyed door has opened.
    f.damage = math.min(f.damage+n, f.unit.health)
    log(s, {event='damage', object=f.id, amount=n, cause=cause})
    if f.damage>=f.unit.health then
      f.alive = false
      log(s, {event='destroyed', object=f.id, kind=f.kind})
      if f.door and s.doors[f.door] and not s.doors[f.door].open then
        s.doors[f.door].open = true
        log(s, {event='doorOpened', door=f.door, cause='destroyed'})
      end
    end
    return
  end
  f.damage = f.damage+n
  log(s, {event='damage', figure=f.id, amount=n, cause=cause})
  -- Failsafe: 2 threat, exhaust, and an Imperial figure that would be defeated recovers 1 damage instead and gains 3
  -- movement points (used whenever it is ready and the threat is there).
  if f.damage>=stat(f, 'health') and not isHero(f) and f.side=='imperial' and s.imperialCards and s.imperialCards.failsafe
    and T.cardReady(s, 'imperial', 'failsafe') and (s.threat or 0)>=2 then
    s.threat = s.threat-2; T.spendCard(s, 'imperial', 'failsafe')
    f.damage = stat(f, 'health')-1
    T.interrupt(s, {kind='order', by=f.id, figure=f.id, mp=3, card=nil})
    return
  end
  if f.damage>=stat(f, 'health') then
    if isHero(f) and not f.wounded then
      f.wounded = true; f.damage = 0; f.strain = math.min(f.strain, stat(f, 'endurance'))
      log(s, {event='wounded', figure=f.id})
    elseif T.incapacitationFor(s, f) then
      -- A mission's rule: incapacitated instead of withdrawn or defeated (Incapacitated).
      T.incapacitate(s, f.id)
    else
      f.alive = false; f.damage = stat(f, 'health')
      log(s, {event=isHero(f) and 'withdrawn' or 'defeated', figure=f.id})
      for _,tid in ipairs(T.carried(f)) do T.drop(s, f.id, tid) end
      if not isHero(f) then T.onDefeat(s, f) end
    end
  end
end
-- When a figure with a card is defeated: Vengeance (a friendly figure with it, next to the defeated one, which was not
-- a Guardian, becomes focused) and Last Stand (another figure of the defeated one's group becomes focused; the guide
-- leaves the choice to its player, here the first in group order: UNSURE, simplified).
function T.onDefeat(s, f)
  for _,id in ipairs(s.order) do
    local o = s.figures[id]
    if o.alive and id~=f.id and o.side==f.side and (T.ability(o, 'vengeance') or T.ability(o, 'forward-vengeance'))
      and not T.hasTrait(f, 'guardian') and T.adjacent(s, id, f.id) then
      o.conditions.focused = true; log(s, {event='focused', figure=id, cause='vengeance'})
      -- Forward Vengeance: and it may move 1 space (an interrupt: 1 movement point).
      if T.ability(o, 'forward-vengeance') then T.interrupt(s, {kind='order', by=id, figure=id, mp=1, ability='forward-vengeance'}) end
    end
    -- Executor: a friendly figure within 3 spaces is defeated; it may interrupt to move up to 2 spaces, then attack (once
    -- a round, counted when it acts on it).
    if o.alive and id~=f.id and o.side==f.side and T.ability(o, 'executor') and T.usedThisRound(s, id, 'executor')<1 then
      local d = T.distance(s, id, f.id)
      if d and d<=3 then T.interrupt(s, {kind='order', by=id, figure=id, mp=2, thenAttack=true, ability='executor'}) end
    end
  end
  if T.ability(f, 'last-stand') then
    for _,id in ipairs(s.groups[f.group].figures) do
      local o = s.figures[id]
      if o.alive and id~=f.id then o.conditions.focused = true; log(s, {event='focused', figure=id, cause='last-stand'}); break end
    end
  end
end
-- Interrupts (Interrupt): an ability that interrupts waits until the choice under way is made, then resolves in full
-- before play goes on (simplified: an interrupt during an attack resolves once the attack is over). s.queue holds them;
-- each is a pending step for its owner's side. Abilities limited to once a round count their uses in s.uses.
function T.interrupt(s, p)
  p.interrupt = true
  s.queue = s.queue or {}
  s.queue[#s.queue+1] = p
end
function T.usedThisRound(s, id, abilityId) return (s.uses and s.uses[id..':'..abilityId]) or 0 end
local function markUsed(s, id, abilityId)
  s.uses = s.uses or {}
  s.uses[id..':'..abilityId] = (s.uses[id..':'..abilityId] or 0)+1
end
local function popInterrupt(s)
  while not s.pending and s.queue and #s.queue>0 do
    local p = table.remove(s.queue, 1)
    local m = s.figures[p.figure]
    if m and m.alive and (not p.only or (s.figures[p.only] and s.figures[p.only].alive)) then s.pending = p end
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

-- Carried tokens (a mission's carry rule): which tokens a figure carries, picked up and dropped as the mission script
-- says. A figure that is defeated or withdraws drops what it carries in its square (logged, for the mission to place).
function T.carried(f)
  local out = {}
  for tid in pairs(f.carrying or {}) do out[#out+1] = tid end
  table.sort(out)
  return out
end
function T.carry(s, fid, tid)
  local f = s.figures[fid]
  f.carrying = f.carrying or {}
  f.carrying[tid] = true
  log(s, {event='carried', figure=fid, token=tid})
end
function T.drop(s, fid, tid)
  local f = s.figures[fid]
  if not (f.carrying and f.carrying[tid]) then return end
  f.carrying[tid] = nil
  log(s, {event='dropped', figure=fid, token=tid, at=key(f.x, f.y)})
end

-- Mission bonuses: an attack bonus that holds while the mission says so, against one target (target=), for one side's
-- attackers (side=) or one attacker (attacker=): damage, accuracy, surge, pierce. The mission script adds and removes
-- them as its conditions change.
function T.addBonus(s, b)
  assert(b.id, 'a bonus needs an id')
  s.bonuses = s.bonuses or {}
  T.removeBonus(s, b.id)
  s.bonuses[#s.bonuses+1] = b
end
function T.removeBonus(s, id)
  s.bonuses = s.bonuses or {}
  for i=#s.bonuses,1,-1 do if s.bonuses[i].id==id then table.remove(s.bonuses, i) end end
end

-- Attackable objects (Attacking Objects) ---------------------------------------------------------------------------
-- A mission may let figures attack objects. spec = {id=, kind=, at={x,y} or door=doorId, health=, defence={...},
-- by='rebel'|'imperial'|'any', blockBeside={side=, amount=}}. A door occupies every square sharing an edge with it. An
-- object never blocks movement or sight (doors block as doors, not as objects), takes no conditions and no strain,
-- and is destroyed (removed) at its health; blockBeside adds block while a figure of that side is next to it.
-- The mission script may change unit.health later (Aftermath's tougher terminals). block= is a fixed block (with
-- defence={} for no dice: Target of Opportunity's door); defencePer={side=, die=} adds one defence die for each figure
-- of that side next to it (Breaking Point's caches).
function T.addObject(s, spec)
  assert(spec.id and not s.figures[spec.id] and not s.objects[spec.id], 'an object needs its own id')
  local o = {id=spec.id, kind=spec.kind, object=true, side='object', by=spec.by or 'rebel', blockBeside=spec.blockBeside, defencePer=spec.defencePer,
    door=spec.door, damage=0, alive=true, conditions={}, w=1, h=1,
    unit={name=spec.kind, health=spec.health, defence=spec.defence or {}, block=spec.block}}
  if spec.door then
    o.squares = {}
    for k in pairs(s.map.doors[spec.door].squares) do
      local x, y = T.parsePos(k)
      if s.map.squares[k] then o.squares[#o.squares+1] = {x, y} end
    end
    table.sort(o.squares, function(a, b) if a[2]~=b[2] then return a[2]<b[2] end return a[1]<b[1] end)
    o.x, o.y = o.squares[1][1], o.squares[1][2]
  else
    o.x, o.y = spec.at[1], spec.at[2]
  end
  s.objects[o.id] = o; s.objectOrder[#s.objectOrder+1] = o.id
  return o
end

-- Abilities and traits ----------------------------------------------------------------------------------------------
-- A card ability by id, or nil. A hero loses its healthy-side abilities when wounded (ability.healthy). Abilities the
-- rules run say so in their own sections below.
local function ability(f, id)
  for _,ab in ipairs(f.unit.abilities or {}) do if ab.id==id and not (ab.healthy and f.wounded) then return ab end end
  return nil
end
T.ability = ability
local function hasTrait(f, trait)
  for _,t in ipairs(f.unit.traits or {}) do if t==trait then return true end end
  return false
end
T.hasTrait = hasTrait
local function strainRoom(f) return isHero(f) and stat(f, 'endurance')-f.strain or 0 end

-- Attacks -------------------------------------------------------------------------------------------------------
-- The surge abilities an attacker may spend surges on: its attack's own list; for heroes, recover 1 strain (Attacks:
-- during a campaign a hero may spend a surge to recover a strain, once an attack); and abilities paid in strain
-- rather than surges that the guide lets a player use while attacking, offered at this step with no surge cost:
-- Havoc Shot (a ranged attack gains Blast 1 for 1 strain). Each may be used once an attack, except with Overload (the
-- same surge ability up to twice: its card surges are offered twice). Disabling Shot adds a Stun surge to ranged attacks.
-- w is the weapon used (the unit's attack unless a special action names another, as Saber Strike does).
-- Class cards add surges: Savage Weaponry (Bleed), Arc Blasters (ranged: +1 damage and Blast 1), and those an attack
-- under way has gained (p.extraSurges: Ferocity's Cleave 1, Cheap Shot's Stun); Rebel Elite makes Havoc Shot Blast 2.
function T.surgeAbilities(f, w, p)
  w = w or f.unit.attack
  local out = {}
  for _,sg in ipairs((w and w.surges) or {}) do out[#out+1] = sg end
  if ability(f, 'overload') then for _,sg in ipairs((w and w.surges) or {}) do out[#out+1] = sg end end
  if ability(f, 'disabling-shot') and w and w.type=='ranged' then out[#out+1] = {cost=1, stun=true, ability='disabling-shot'} end
  if T.holds(f, 'savageWeaponry') then out[#out+1] = {cost=1, bleed=true, ability='savageWeaponry'} end
  if T.holds(f, 'arcBlasters') and w and w.type=='ranged' then out[#out+1] = {cost=1, damage=1, blast=1, ability='arcBlasters'} end
  for _,sg in ipairs((p and p.extraSurges) or {}) do out[#out+1] = sg end
  if isHero(f) then out[#out+1] = {cost=1, recover=1, general=true} end
  if ability(f, 'havoc-shot') and w and w.type=='ranged' then
    out[#out+1] = {cost=0, strain=1, blast=T.holds(f, 'rebelElite') and 2 or 1, ability='havoc-shot'}
  end
  return out
end

-- May figure f use a second action to attack in the same activation? Heroes may (Actions: only a figure without a
-- Deployment card may attack with both actions); any other figure only with Assault (keywords.assault).
function T.attacksAgain(f)
  return isHero(f) or (f.unit.keywords and f.unit.keywords.assault) == true
end

-- The ways figure id may attack now: {target=, space=} for each hostile figure it may target, and for a large target
-- each of its squares it may target (Large Figures: the attack targets one square, used for sight, counting and Blast).
-- Ranged: in line of sight of that square. Melee: next to it, or within 2 spaces and in sight with Reach. Awkward
-- figures cannot target figures next to them. Accuracy is checked later: a ranged attack may target anything in sight.
function T.attackChoices(s, id, weapon)
  local f = s.figures[id]
  local w = weapon or f.unit.attack
  local out = {}
  if not w then return out end
  for _,tid in ipairs(s.order) do
    local t = s.figures[tid]
    if t.alive and T.hostile(t, f) and not t.incapacitated then
      local spaces = {false}
      if t.w>1 or t.h>1 then
        spaces = {}
        for _,sq in ipairs(T.squaresOf(t)) do spaces[#spaces+1] = key(sq[1], sq[2]) end
      end
      for _,space in ipairs(spaces) do
        local sp = space or nil
        local ok = nil
        if w.type=='melee' then
          ok = T.adjacent(s, id, tid, sp)
          if not ok and w.reach then local d = T.distance(s, id, tid, sp); ok = d~=nil and d<=2 and T.sight(s, id, tid, sp) end
        else
          ok = T.sight(s, id, tid, sp)
        end
        if ok and w.awkward and T.adjacent(s, id, tid, sp) then ok = false end
        if ok then out[#out+1] = {target=tid, space=sp} end
      end
    end
  end
  -- Objects the mission lets this side attack. Melee: from a square next to (or in) the object's square; a door only
  -- from one of its own squares, or next to one with Reach (FAQ). Ranged: in sight of that square.
  local mine = {}
  for _,sq in ipairs(T.squaresOf(f)) do mine[key(sq[1], sq[2])] = true end
  for _,oid in ipairs(s.objectOrder) do
    local o = s.objects[oid]
    if o.alive and (o.by=='any' or o.by==f.side) then
      for _,sq in ipairs(T.squaresOf(o)) do
        local k = key(sq[1], sq[2])
        local sp = (#T.squaresOf(o)>1) and k or nil
        local ok = nil
        if w.type=='melee' then
          if o.door then ok = mine[k] or (w.reach and T.adjacent(s, id, oid, k))
          else
            ok = mine[k] or T.adjacent(s, id, oid, sp)
            if not ok and w.reach then local d = T.distance(s, id, oid, sp); ok = d~=nil and d<=2 and T.sight(s, id, oid, sp) end
          end
        else
          ok = mine[k] or T.sight(s, id, oid, sp)
        end
        if ok then out[#out+1] = {target=oid, space=sp} end
      end
    end
  end
  return out
end
-- Arsenal and Epic Arsenal: the attack pool is any count attack dice (at most max of one colour). The pools a weapon
-- may roll, each as colours joined by '+', in colour order; {false} for a weapon with fixed dice.
local COLOURS = {'blue', 'green', 'red', 'yellow'}
function T.pools(w)
  if not w.pool then return {false} end
  local out, pick = {}, {}
  local function walk(i, left)
    if left==0 then out[#out+1] = table.concat(pick, '+') return end
    if i>#COLOURS then return end
    for n=math.min(left, w.pool.max or left),0,-1 do
      for _=1,n do pick[#pick+1] = COLOURS[i] end
      walk(i+1, left-n)
      for _=1,n do pick[#pick] = nil end
    end
  end
  walk(1, w.pool.count)
  return out
end
local function poolDice(w, pool)
  if pool then local out = {} for c in pool:gmatch('[^+]+') do out[#out+1] = c end return out end
  return w.dice
end
-- The figures id may attack (each once, whichever square).
function T.targets(s, id)
  local out, seen = {}, {}
  for _,c in ipairs(T.attackChoices(s, id)) do if not seen[c.target] then seen[c.target] = true; out[#out+1] = c.target end end
  return out
end

local function subsets(abilities, budget, strainBudget)
  local out = {}
  local chosen = {}
  local function walk(i, cost, strain)
    if i>#abilities then
      local t = {}
      for j,v in ipairs(chosen) do t[j] = v end
      out[#out+1] = t
      return
    end
    walk(i+1, cost, strain)
    local c, st = abilities[i].cost or 1, abilities[i].strain or 0
    if cost+c<=budget and strain+st<=strainBudget then chosen[#chosen+1] = i; walk(i+1, cost+c, strain+st); chosen[#chosen] = nil end
  end
  walk(1, 0, 0)
  return out
end

-- Rerolls (Attacks step 3): which reroll abilities each side may still use now. The attacker's first, then the
-- defender's; each ability once an attack, each die at most once an attack whoever rerolls it.
--   Squad Training (attacker): next to another friendly Trooper, reroll one attack die.
--   Targeting Computer (attacker): reroll one attack die.
--   Cower (defender): next to a friendly figure, reroll one defence die.
--   Foresight (defender, a hero): pay 1 strain, not past endurance, to reroll one defence die.
local function friendBeside(s, f, trait)
  for _,id in ipairs(s.order) do
    local o = s.figures[id]
    if o.alive and id~=f.id and o.side==f.side and (trait==nil or hasTrait(o, trait)) and T.adjacent(s, f.id, id) then return true end
  end
  return false
end
local REROLLS = {
  ['squad-training'] = {side='attack', may=function(s, f) return friendBeside(s, f, 'trooper') end},
  ['targeting-computer'] = {side='attack', may=function() return true end},
  ['cower'] = {side='defence', may=function(s, f) return friendBeside(s, f) end},
  ['foresight'] = {side='defence', strain=1, may=function(s, f) return strainRoom(f)>=1 end},
  ['inspiring'] = {side='attack', granted=true},
}
-- Inspiring: another friendly figure within 3 spaces of the attacker has it.
local function inspired(s, f)
  for _,id in ipairs(s.order) do
    local o = s.figures[id]
    if o.alive and id~=f.id and o.side==f.side and ability(o, 'inspiring') then
      local d = T.distance(s, id, f.id)
      if d and d<=3 then return true end
    end
  end
  return false
end
local function rerollChoices(s, p, side)
  local out = {}
  local f = T.thing(s, side=='attack' and p.attacker or p.target)
  for _,ab in ipairs(f.unit.abilities or {}) do
    local r = REROLLS[ab.id]
    if r and not r.granted and r.side==side and not p.used[ab.id] and r.may(s, f) then
      for i in ipairs(p.rolls[side]) do
        if not p.rerolled[side][i] then out[#out+1] = {ability=ab.id, die=i} end
      end
    end
  end
  if side=='attack' and not f.object and not p.used.inspiring and inspired(s, f) then
    for i in ipairs(p.rolls[side]) do if not p.rerolled[side][i] then out[#out+1] = {ability='inspiring', die=i} end end
  end
  -- Force Adept: 1 strain, the holder or a friendly attacker rerolls a die. Assault Armor: exhaust, reroll a black die.
  if side=='attack' and not f.object and not p.used.forceAdept then
    for _,id in ipairs(s.order) do
      local g = s.figures[id]
      if g.alive and g.side==f.side and T.holds(g, 'forceAdept') and strainRoom(g)>=1 then
        for i in ipairs(p.rolls[side]) do if not p.rerolled[side][i] then out[#out+1] = {ability='forceAdept', die=i, by=id} end end
        break
      end
    end
  end
  if side=='defence' and not f.object and T.holds(f, 'assaultArmor') and T.cardReady(s, 'imperial', 'assaultArmor') then
    for i,r in ipairs(p.rolls[side]) do if r.colour=='black' and not p.rerolled[side][i] then out[#out+1] = {ability='assaultArmor', die=i} end end
  end
  return out
end

-- Modifiers (Attacks step 4), in the guide's order: conditions first (the FAQ times them as mission rules), then the
-- defender's abilities, then each evade removes a surge.
--   Hidden attacker: +1 surge. Weakened attacker: -1 surge. Weakened defender: -1 evade (its condition card).
--   Printed block on the card (the elite E-Web). Cunning: each evade left adds a block.
--   Sentinel: a friendly figure with Sentinel next to the targeted square adds a block when a non-Guardian defends;
--   Protector: likewise for any friendly defender; one Sentinel or Protector an attack.
--   Printed evade on the card (the Elite Royal Guard). Distracting: a friendly figure with it next to the targeted
--   square adds an evade. Aim: an attacker that has not left its square this activation adds 1 damage and 2 accuracy.
--   Scattergun, ACP Scattergun: against a target next to it, 1 or 2 more damage.
local function modifiers(s, p)
  local f, t = s.figures[p.attacker], T.thing(s, p.target)
  local atk, def = T.totals(p.rolls.attack), T.totals(p.rolls.defence)
  local r = {damage=atk.damage, surge=atk.surge, accuracy=atk.accuracy, block=def.block+(t.unit.block or 0),
    evade=def.evade+(t.unit.evade or 0), dodge=def.dodge}
  if ability(f, 'aim') and not (s.active and s.active.figure==f.id and s.active.did.moved) then
    r.damage = r.damage+1; r.accuracy = r.accuracy+2
  end
  local scatter = ability(f, 'scattergun') or ability(f, 'acp-scattergun')
  if scatter and T.adjacent(s, f.id, t.id, p.space) then r.damage = r.damage+(scatter.damage or 1) end
  for _,id in ipairs(s.order) do
    local o = s.figures[id]
    if o.alive and id~=t.id and o.side==t.side and ability(o, 'distracting') and T.adjacent(s, id, t.id, p.space) then r.evade = r.evade+1 break end
  end
  r.pierce = 0
  for _,b in ipairs(s.bonuses or {}) do
    if (b.target==nil or b.target==t.id) and (b.side==nil or b.side==f.side) and (b.attacker==nil or b.attacker==f.id) then
      r.damage = r.damage+(b.damage or 0); r.accuracy = r.accuracy+(b.accuracy or 0)
      r.surge = r.surge+(b.surge or 0); r.pierce = r.pierce+(b.pierce or 0)
      r.block = r.block+(b.block or 0); r.evade = r.evade+(b.evade or 0)
    end
  end
  if t.blockBeside then
    for _,id in ipairs(s.order) do
      local o = s.figures[id]
      if o.alive and o.side==t.blockBeside.side and T.adjacent(s, id, t.id) then r.block = r.block+t.blockBeside.amount break end
    end
  end
  if f.conditions.hidden then r.surge = r.surge+1 end
  if f.conditions.weakened then r.surge = math.max(0, r.surge-1) end
  T.cardModifiers(s, p, f, t, r)
  if t.conditions.weakened then r.evade = math.max(0, r.evade-1) end
  if ability(t, 'cunning') then r.block = r.block+r.evade end
  for _,id in ipairs(s.order) do
    local o = s.figures[id]
    if o.alive and id~=t.id and o.side==t.side and ((ability(o, 'sentinel') and not hasTrait(t, 'guardian')) or ability(o, 'protector'))
      and T.adjacent(s, id, t.id, p.space) then
      r.block = r.block+1
      r.sentinel = id
      break
    end
  end
  r.surge = math.max(0, r.surge-r.evade)
  return r
end

local continueAttack = nil
local currentOpts = {}

-- Declare an attack. ctx.after says what follows it: 'action' (an attack action, then bleeding and perhaps the end of
-- the activation), 'special' (part of a special action, the same), 'order' (an Executive Order: back to the officer),
-- and ctx.by names the figure whose action it is. ctx.remove takes one die out of the defence pool (Precise Strike).
-- Pools: a focused attacker must add a green die, then focused goes (Focus).
-- ctx.weapon names a weapon other than the unit's attack (Saber Strike), ctx.pool the dice chosen (Arsenal), ctx.pierce
-- extra Pierce (Ambush), and ctx.left the attacks still to make in a Brutality (with ctx.exclude, the targets used).
-- Relentless: declaring an attack at a figure within 3 spaces, that figure suffers 1 strain.
local finishAttack = nil
-- The attack is declared first (stage 'declare': the attacker's side, then the other, may use class cards), and only then
-- are the dice rolled, the focused attacker adding its green die.
local function beginAttack(s, f, t, space, random, ctx)
  local w = ctx.weapon or f.unit.attack
  local pool, defence = {}, {}
  for i,c in ipairs(poolDice(w, ctx.pool)) do pool[i] = c end
  for i,c in ipairs(t.unit.defence) do defence[i] = c end
  if ctx.remove then table.remove(defence, ctx.remove) end
  if t.defencePer then
    for _,id in ipairs(s.order) do
      local o = s.figures[id]
      if o.alive and o.side==t.defencePer.side and T.adjacent(s, id, t.id) then defence[#defence+1] = t.defencePer.die end
    end
  end
  if not t.object and T.holds(t, 'cloakingDevice') then defence[#defence+1] = 'white' end
  if ctx.noDefence then defence = {} end
  s.pending = {kind='attack', stage='declare', windowIndex=1, attacker=f.id, target=t.id, space=space, melee=w.type=='melee',
    distance=T.distance(s, f.id, t.id, space), hidden=t.conditions.hidden==true, targetWasWounded=t.wounded,
    pool=pool, defencePool=defence, rerolled={attack={}, defence={}}, cardUsed={}, prompts={},
    boost={damage=ctx.damage or 0, accuracy=ctx.accuracy or 0, surge=0, pierce=0, block=0, evade=0},
    extraSurges=ctx.extraSurges, quickDraw=ctx.quickDraw, charge=ctx.charge, stunAfter=ctx.stunAfter, removeWhite=ctx.removeWhite,
    used={}, after=ctx.after or 'action', by=ctx.by or f.id, weapon=ctx.weapon, pierce=ctx.pierce, left=ctx.left, exclude=ctx.exclude,
    allowed=ctx.allowed, random=currentOpts.random, interrupt=s.active==nil or nil}
  if ability(f, 'relentless') and not t.object and (s.pending.distance or math.huge)<=3 then T.sufferStrain(s, t, 1, 'relentless') end
  if not t.alive then s.pending.rolls = {attack={}, defence={}}; finishAttack(s, s.pending) return end
  continueAttack(s)
end
-- Roll the pools once the declare window closes. Ferocity: a focused Gaarkhan adds a red die, not a green one.
local function rollAttack(s, p)
  local f = s.figures[p.attacker]
  -- The dice come from the choice that closes the declare window, or else the one that declared the attack.
  local random = currentOpts.random or p.random or math.random
  p.random = nil
  if f.conditions.focused then
    if T.holds(f, 'ferocity') then
      p.pool[#p.pool+1] = 'red'
      p.extraSurges = p.extraSurges or {}
      p.extraSurges[#p.extraSurges+1] = {cost=1, cleave=1, ability='ferocity'}
    else
      p.pool[#p.pool+1] = 'green'
    end
    f.conditions.focused = nil
  end
  if p.removeWhite then
    local keep = {}
    for _,c in ipairs(p.defencePool) do if c~='white' then keep[#keep+1] = c end end
    p.defencePool = keep
  end
  log(s, {event='attackDeclared', attacker=f.id, target=p.target, space=p.space, attackPool=p.pool, defencePool=p.defencePool})
  p.rolls = {attack=T.rollPool(p.pool, random), defence=T.rollPool(p.defencePool, random)}
  p.stage = 'rerolls'
end

-- After the attack: what started it carries on.
-- Return Fire: a figure that suffered no damage from an attack at it may interrupt to attack the attacker (once a round).
-- Opportunist: after its attack deals damage, the attacker may move 1 space. Brutality: its second attack comes next.
local afterAction = nil
local function hasWeaponTrait(f, trait)
  for _,x in ipairs((f.unit.attack and f.unit.attack.traits) or {}) do if x==trait then return true end end
  return false
end
local function mayAttackNow(s, m, target)
  if m.conditions.stunned then return false end
  for _,c in ipairs(T.attackChoices(s, m.id)) do if c.target==target then return true end end
  return false
end
finishAttack = function(s, p)
  local f, t = s.figures[p.attacker], T.thing(s, p.target)
  f.conditions.hidden = nil
  T.cardsAfterAttack(s, p, f, t)
  -- Rage: after an attack in which it suffered 3 or more damage, Gaarkhan becomes focused, but not if it wounded him.
  if t.alive and ability(t, 'rage') and (p.dealt or 0)>=3 and t.wounded==p.targetWasWounded then t.conditions.focused = true end
  s.pending = nil
  if not t.object and t.alive and f.alive and (p.dealt or 0)==0 and ability(t, 'return-fire')
    and T.usedThisRound(s, t.id, 'return-fire')<1 and mayAttackNow(s, t, f.id) then
    T.interrupt(s, {kind='order', by=t.id, figure=t.id, mp=0, attack=true, only=f.id, ability='return-fire'})
  end
  if f.alive and (p.dealt or 0)>0 and ability(f, 'opportunist') then
    T.interrupt(s, {kind='order', by=f.id, figure=f.id, mp=1, ability='opportunist'})
  end
  if p.after=='brutality' and (p.left or 0)>0 and f.alive then
    local exclude = {}
    for k in pairs(p.exclude or {}) do exclude[k] = true end
    exclude[p.target] = true
    s.pending = {kind='followAttack', by=p.by, figure=f.id, second=true, left=p.left, exclude=exclude, allowed=p.allowed, melee=p.melee and p.allowed~=nil}
    return
  end
  if p.charge then T.rampage(s, f) end
  if p.after=='order' then afterAction(s, s.figures[p.by])
  elseif p.after=='action' or p.after=='special' or p.after=='brutality' then afterAction(s, f) end
end

-- The figures a Cleave may hit: other hostile figures the attacker could target with this attack.
local function cleaveChoices(s, p)
  local out = {}
  for _,tid in ipairs(T.targets(s, p.attacker)) do if tid~=p.target then out[#out+1] = tid end end
  return out
end

-- Calculate the result (Attacks steps 6 and 7) and apply it. Then, after the attack resolves: conditions on the target
-- (or, for a beneficial one such as Focus, on the attacker) only if the target suffered damage; Blast on every other
-- figure next to the targeted square, likewise, not reduced by block and never the targeted figure itself; Recover
-- (strain or damage) even on a miss (Miss). Cleave is a choice, made next.
local function resolveAttack(s, spend)
  local p = s.pending
  local f, t = s.figures[p.attacker], T.thing(s, p.target)
  local w = p.weapon or f.unit.attack
  local abilities = T.surgeAbilities(f, w, p)
  local r = p.result
  local damage, accuracy, pierce = r.damage, r.accuracy+(w.accuracy or 0), (w.pierce or 0)+(p.pierce or 0)+(r.pierce or 0)
  local fx = {recover=0, heal=0, blast=0, cleave=w.cleave or 0, bleed=w.bleed}
  for _,i in ipairs(spend) do
    local ab = abilities[i]
    damage = damage+(ab.damage or 0); accuracy = accuracy+(ab.accuracy or 0); pierce = pierce+(ab.pierce or 0)
    fx.recover = fx.recover+(ab.recover or 0); fx.heal = fx.heal+(ab.heal or 0)
    fx.blast = math.max(fx.blast, ab.blast or 0); fx.cleave = math.max(fx.cleave, ab.cleave or 0)
    for _,c in ipairs({'stun', 'bleed', 'weaken', 'focus'}) do if ab[c] then fx[c] = true end end
    if ab.strain then T.sufferStrain(s, f, ab.strain, ab.ability) end
  end
  -- A ranged attack needs at least 1 accuracy even against a target next to it, or an object in its own square.
  local needed = p.melee and 0 or math.max(1, p.distance or math.huge)+(p.hidden and 2 or 0)
  local missed = r.dodge>0 or (not p.melee and accuracy<needed) or p.decoy==true
  local dealt = missed and 0 or math.max(0, damage-math.max(0, r.block-pierce))
  p.dealt = dealt
  p.hurt = {}
  if dealt>0 and not t.object and not p.heavy then p.hurt[t.id] = true end
  p.havoc = false
  for _,i in ipairs(spend) do if abilities[i].ability=='havoc-shot' then p.havoc = true end end
  log(s, {event='attack', attacker=f.id, target=t.id, space=p.space, attack=p.rolls.attack, defence=p.rolls.defence, spend=spend,
    damage=damage, block=r.block, pierce=pierce, accuracy=accuracy, needed=needed, missed=missed, dealt=dealt, sentinel=r.sentinel})
  -- Heavy Pressure: a hero suffers the attack's damage as strain instead.
  if not missed then
    if p.heavy and not t.object and isHero(t) then T.sufferStrain(s, t, dealt, 'heavyPressure') else T.harm(s, t, dealt, 'attack') end
  end
  if dealt>0 then
    if t.alive and not t.object then
      if fx.stun then t.conditions.stunned = true end
      if fx.bleed then t.conditions.bleeding = true end
      if fx.weaken then t.conditions.weakened = true end
    end
    if fx.focus and f.alive then f.conditions.focused = true end
    if fx.blast>0 then
      local near = {}
      for _,id in ipairs(s.order) do
        local o = s.figures[id]
        if o.alive and id~=t.id and T.adjacent(s, id, t.id, p.space) then near[#near+1] = o end
      end
      for _,o in ipairs(near) do T.harm(s, o, fx.blast, 'blast'); p.hurt[o.id] = true end
    end
  end
  if fx.recover>0 and isHero(f) then f.strain = math.max(0, f.strain-fx.recover) end
  if fx.heal>0 and f.alive then f.damage = math.max(0, f.damage-fx.heal) end
  if dealt>0 and fx.cleave>0 and f.alive and #cleaveChoices(s, p)>0 then
    p.stage, p.cleave = 'cleave', fx.cleave
    return
  end
  p.stage, p.windowIndex = 'after', 1
  continueAttack(s)
end

-- Move the attack on until someone has a choice to make (or it is over).
-- The card windows (declare, modify, after) each give the attacker's side, then the other side, the chance to use class
-- cards; a card that asks a player to choose (Prey Upon Doubt, Suppressive Fire) waits in p.prompts.
local function windowWaits(s, p)
  local a = s.figures[p.attacker].side
  while p.windowIndex<=2 do
    if p.prompts and #p.prompts>0 then return true end
    p.windowSide = p.windowIndex==1 and a or opposite(a)
    if #T.attackCards(s, p, p.windowSide)>0 then return true end
    p.windowIndex = p.windowIndex+1
  end
  return p.prompts~=nil and #p.prompts>0
end
continueAttack = function(s)
  local p = s.pending
  if p.stage=='declare' then
    if windowWaits(s, p) then return end
    rollAttack(s, p)
  end
  if p.stage=='rerolls' then
    if #rerollChoices(s, p, 'attack')>0 then return end
    p.stage = 'defenceRerolls'
  end
  if p.stage=='defenceRerolls' then
    if #rerollChoices(s, p, 'defence')>0 then return end
    p.stage, p.windowIndex = 'modify', 1
  end
  if p.stage=='modify' then
    if windowWaits(s, p) then return end
    p.stage = 'surges'
    p.result = modifiers(s, p)
  end
  if p.stage=='surges' then
    local f = s.figures[p.attacker]
    local options = subsets(T.surgeAbilities(f, p.weapon, p), p.result.surge, strainRoom(f))
    if #options>1 then return end
    resolveAttack(s, {})
    return
  end
  if p.stage=='after' then
    if windowWaits(s, p) then return end
    finishAttack(s, p)
  end
end


-- Activations ------------------------------------------------------------------------------------------------------
local endFigure = nil

-- The status phase (R7), in the guide's order for a campaign: threat rises by the threat level, every card is
-- readied, the mission script's opts.endOfRound runs for the deploy-and-reinforce step and the mission's end-of-round
-- rules, then the Imperial player's end-of-round abilities (Self-Destruct: a choice, so the round waits for it), and
-- the round counter goes up. In a skirmish there is no threat, and initiative passes.
local function finishRound(s)
  s.pending = nil
  s.uses = {}
  s.phase = 'activation'
  s.round = s.round+1
  if s.mode=='skirmish' then s.initiative = opposite(s.initiative) end
  s.turn = s.initiative
  if not T.hasReady(s, s.turn) then s.turn = opposite(s.turn) end
  log(s, {event='roundStart', round=s.round})
end
local function selfDestructors(s, decided)
  local out = {}
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if f.alive and ability(f, 'self-destruct') and not decided[id] then out[#out+1] = id end
  end
  return out
end
-- After the mission's end-of-round effects, the Imperial player's: class cards (Weary Target, Hidden Detonators, Shock and
-- Awe), then Self-Destruct.
local function endOfRoundAbilities(s)
  if #selfDestructors(s, {})>0 then
    s.pending = {kind='endOfRound', decided={}, chooser='imperial'}
    return
  end
  finishRound(s)
end
T.endOfRoundAbilities = endOfRoundAbilities
local function statusPhase(s)
  s.phase = 'status'
  log(s, {event='roundEnd', round=s.round})
  if s.threatLevel and s.mode~='skirmish' then s.threat = math.min(20, (s.threat or 0)+s.threatLevel) end
  for _,gid in ipairs(s.groupOrder) do s.groups[gid].used = 0 end
  -- The Empire's class cards are readied now; a hero readies its own at the start of each of its activations.
  for k in pairs(s.exhausted or {}) do if k:sub(1, 9)=='imperial:' then s.exhausted[k] = nil end end
  if currentOpts.endOfRound then currentOpts.endOfRound(s, s.round) end
  if T.openWindow(s, 'endOfRound', {sides={'imperial', 'rebel'}}) then return end
  endOfRoundAbilities(s)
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

-- The end of a figure's activation: unspent movement points are lost; Weakened goes (its card: at the end of your
-- activation); Lone Wolf (healthy side only): with no friendly figure beside it, the hero recovers 1 strain.
local endFigureFinish = nil
endFigure = function(s)
  local a = s.active
  if not s.pending and T.openWindow(s, 'endActivation', {sides={'imperial'}, figure=a.figure}) then return end
  endFigureFinish(s)
end
T.endFigureFinish = function(s) endFigureFinish(s) end
endFigureFinish = function(s)
  local a = s.active
  local f = s.figures[a.figure]
  if f and f.alive then
    if f.conditions.weakened then f.conditions.weakened = nil; log(s, {event='discard', figure=f.id, condition='weakened'}) end
    if ability(f, 'lone-wolf') and f.strain>0 and not friendBeside(s, f) then
      f.strain = f.strain-1; log(s, {event='recover', figure=f.id, strain=1, cause='lone-wolf'})
    end
  end
  log(s, {event='activationEnd', figure=a.figure})
  a.figure = nil; a.mp = 0; a.actions = 0
  local left = {}
  for _,id in ipairs(a.remaining) do if s.figures[id].alive then left[#left+1] = id end end
  a.remaining = left
  if #left==0 then
    -- A figure that acts after others (a mission's actsAfter rule) takes its actions now, then play goes on as it would
    -- have after the activation that triggered it.
    local queue = a.extra and a.chain or T.actsAfterQueue(s, s.groups[a.group])
    local resume = a.extra and a.resumeTurn or s.turn
    s.active = nil
    -- opts.activationEnd(s, group): the runner's hook, once a group's activation is over and before anything follows it.
    if not a.extra and currentOpts.activationEnd then currentOpts.activationEnd(s, a.group) end
    while queue and #queue>0 do
      local nx = table.remove(queue, 1)
      local g = s.figures[nx.figure]
      if g and g.alive then
        s.active = {group=nx.group, remaining={}, extra=true, chain=queue, resumeTurn=resume, rule=nx.rule,
          figure=nx.figure, actions=nx.actions, mp=0, did={}, strainMP=0}
        s.turn = g.side
        log(s, {event='activated', figure=nx.figure, extra=true, rule=nx.rule})
        return
      end
    end
    s.turn = resume
    nextTurn(s)
  end
end

afterAction = function(s, f)
  local a = s.active
  -- Bleeding costs only the figure's own actions in its own activation (the Bleeding card).
  if f.alive and f.conditions.bleeding and a and a.figure==f.id then T.sufferStrain(s, f, 1, 'bleeding') end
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
  if s.figures[fid].incapacitated then a.actions = s.figures[fid].incapacitated.actions end
  log(s, {event='activated', figure=fid})
  -- A hero readies its Item and Class cards at the start of its activation (Activation).
  local prefix = fid..':'
  for k in pairs(s.exhausted or {}) do if k:sub(1, #prefix)==prefix then s.exhausted[k] = nil end end
  -- Quick Draw: as a hostile figure starts its activation, a figure with it may pay 2 strain to interrupt and attack it
  -- with a pistol; once a round, twice with two activations a round.
  local mover = s.figures[fid]
  for _,id in ipairs(s.order) do
    local j = s.figures[id]
    local ab = j.alive and T.hostile(j, mover) and ability(j, 'quick-draw')
    if ab then
      local limit = (s.groups[j.group].activations or 1)>=2 and 2 or 1
      if strainRoom(j)>=(ab.strain or 2) and hasWeaponTrait(j, 'pistol') and T.usedThisRound(s, id, 'quick-draw')<limit and mayAttackNow(s, j, fid) then
        T.interrupt(s, {kind='order', by=id, figure=id, mp=0, attack=true, only=fid, strain=ab.strain or 2, ability='quick-draw'})
      end
    end
  end
end

-- Move a figure to a position it reached; a Massive figure that stops on figures pushes them aside, and if it is the
-- active figure it moves no more this activation (Massive). Exiting its square counts for Tripod.
local function moveTo(s, f, dest, how)
  local from = T.posKey(f.x, f.y, f.w, f.h)
  local watchers = T.disengageWatch(s, f)
  f.x, f.y, f.w, f.h = dest.x, dest.y, dest.w, dest.h
  log(s, {event='move', figure=f.id, to=T.posKey(dest.x, dest.y, dest.w, dest.h), cost=dest.cost, how=how})
  local a = s.active
  if a and a.figure==f.id and from~=T.posKey(f.x, f.y, f.w, f.h) then a.did.moved = true end
  if T.isMassive(f) then
    local pushed = T.pushAside(s, f.id)
    if #pushed>0 then
      log(s, {event='pushed', by=f.id, figures=pushed})
      if a and a.figure==f.id then a.mp = 0; a.did.massiveStop = true end
    end
  end
  T.disengageCheck(s, f, watchers)
end

-- Legal choices --------------------------------------------------------------------------------------------------
local KEY_FIELDS = {'type', 'group', 'figure', 'to', 'target', 'space', 'condition', 'ability', 'with', 'remove', 'die', 'pool', 'target2',
  'card', 'option', 'colour'}
function T.actionKey(a)
  local parts = {}
  for i,k in ipairs(KEY_FIELDS) do parts[i] = a[k]~=nil and tostring(a[k]) or '' end
  local spend = ''
  if a.spend then
    local t = {}
    for i,v in ipairs(a.spend) do t[i] = v end
    table.sort(t)
    spend = table.concat(t, '+')
  end
  parts[#parts+1] = spend
  return table.concat(parts, '|')
end

-- Who may interact with what (I4): the guide lets any figure interact; a mission may lock doors (s.allow[id] = false)
-- or keep tokens to the Rebels, which in a campaign we take as the default for Imperial figures (s.allow[id] = true
-- opens one to them). A table keyed by side settles it for that side only ({imperial=false}: locked to the Empire). Crates are taken by heroes in a campaign (Crate Tokens), and by other figures where the mission
-- allows. Non-Sentient figures cannot interact.
-- A table with figures or carrier keeps it to those figures, or to whoever carries that token (a keycard), and
-- shuts everyone else out.
local function mayInteract(s, f, id, kind)
  if ability(f, 'non-sentient') then return false end
  local rule = s.allow[id]
  if type(rule)=='table' then
    if rule.test then return false end
    if rule.figures or rule.carrier then
      rule = (rule.figures and rule.figures[f.id]==true) or (rule.carrier~=nil and f.carrying~=nil and f.carrying[rule.carrier]==true)
    else
      rule = rule[f.side]
    end
  end
  if rule==true then return true end
  if rule==false then return false end
  if kind=='crate' then return T.isHero(f) end
  if f.side=='rebel' or s.mode=='skirmish' then return true end
  return kind=='door'
end
local function nextToSquare(s, f, x, y)
  for _,sq in ipairs(T.squaresOf(f)) do
    local dx, dy = x-sq[1], y-sq[2]
    if dx==0 and dy==0 then return true end
    if math.abs(dx)<=1 and math.abs(dy)<=1 and T.canStep(s, sq[1], sq[2], dx, dy, 'sight') then return true end
  end
  return false
end

-- Positions a figure may be placed in within n spaces of where it stands (Pounce): some square of its base within n
-- spaces, counted as spaces are counted, in either orientation, every square free and one it may end on.
local function placements(s, f, n)
  local within = {}
  local prep = T.prepared(s).count
  local dist, queue, head = {}, {}, 1
  for _,sq in ipairs(T.squaresOf(f)) do local k = key(sq[1], sq[2]); dist[k] = 0; queue[#queue+1] = sq end
  while head<=#queue do
    local sq = queue[head]; head = head+1
    local k = key(sq[1], sq[2])
    if dist[k]<n then
      local row = prep[k]
      for i,d in ipairs(T.DIRECTIONS) do
        local nk = key(sq[1]+d[1], sq[2]+d[2])
        if row and row[i] and dist[nk]==nil then dist[nk] = dist[k]+1; queue[#queue+1] = {sq[1]+d[1], sq[2]+d[2]} end
      end
    end
  end
  local occ = T.occupancy(s)
  local free = T.figureHas(f, 'mobile') or T.figureHas(f, 'massive')
  local seen, out = {}, {}
  local shapes = {{f.w, f.h}}
  if f.w~=f.h then shapes[2] = {f.h, f.w} end
  for k,d in pairs(dist) do
    local x, y = T.parsePos(k)
    for _,sh in ipairs(shapes) do
      for ax=x-sh[1]+1,x do for ay=y-sh[2]+1,y do
        local pk = T.posKey(ax, ay, sh[1], sh[2])
        if not seen[pk] then
          seen[pk] = true
          local ok = pk~=T.posKey(f.x, f.y, f.w, f.h)
          for _,sq in ipairs(T.footprint(ax, ay, sh[1], sh[2])) do
            local sk = key(sq[1], sq[2])
            local here = s.map.squares[sk]
            if not here or (occ[sk] and occ[sk]~=f.id) or (not free and (here.terrain=='blocking' or here.terrain=='impassable')) then ok = false end
          end
          if ok then out[#out+1] = {key=pk, x=ax, y=ay, w=sh[1], h=sh[2]} end
        end
      end end
    end
  end
  table.sort(out, function(a, b) return a.key<b.key end)
  return out
end

-- Whose choice is it now? The side of the figure activating, or of whoever a pending step waits on: the defender for
-- its rerolls, the Imperial player for end-of-round abilities, the attacker otherwise.
function T.chooser(s)
  local p = s.pending
  if p then
    if p.chooser then return p.chooser end
    if p.kind=='attack' then
      if p.prompts and #p.prompts>0 then return p.prompts[1].side end
      if p.stage=='declare' or p.stage=='modify' or p.stage=='after' then return p.windowSide or s.figures[p.attacker].side end
      if p.stage=='defenceRerolls' then return T.thing(s, p.target).side end
      return s.figures[p.attacker].side
    end
    if p.kind=='window' then return (p.prompts and #p.prompts>0 and p.prompts[1].side) or p.sides[p.index] end
    if p.by then return s.figures[p.by].side end
  end
  return s.turn
end

-- One choice for each attack choice and each pool the weapon may roll (Arsenal).
local function addAttacks(add, base, f, choices, w)
  for _,c in ipairs(choices) do
    for _,pool in ipairs(T.pools(w or f.unit.attack)) do
      local o = {}
      for k,v in pairs(base) do o[k] = v end
      o.target, o.space, o.pool = c.target, c.space, pool or nil
      add(o)
    end
  end
end
-- Squares a small figure may be pushed into, 1 space from where it stands (Slam).
local function pushSquares(s, m)
  local out, occ = {}, T.occupancy(s)
  for _,d in ipairs(T.DIRECTIONS) do
    local x, y = m.x+d[1], m.y+d[2]
    local k = key(x, y)
    local here = s.map.squares[k]
    if here and not occ[k] and here.terrain~='blocking' and here.terrain~='impassable' and T.canStep(s, m.x, m.y, d[1], d[2], 'move') then out[#out+1] = k end
  end
  table.sort(out)
  return out
end

-- The choices of one type (or every type when want is nil) open to whoever must choose now.
function T.options(s, want)
  local out = {}
  local function wants(t) return want==nil or want==t end
  local function add(o) if wants(o.type) then o.key = T.actionKey(o); out[#out+1] = o end end
  if s.stalled then return out end
  local p = s.pending
  if p then
    if p.kind=='attack' and p.prompts and #p.prompts>0 then
      if wants('choose') then for _,opt in ipairs(p.prompts[1].options) do add({type='choose', option=opt}) end end
      return out
    end
    if p.kind=='attack' then
      if p.stage=='declare' or p.stage=='modify' or p.stage=='after' then
        if wants('card') then
          for _,c in ipairs(T.attackCards(s, p, p.windowSide)) do c.type = 'card'; add(c) end
          add({type='card'})
        end
      elseif p.stage=='rerolls' or p.stage=='defenceRerolls' then
        if wants('reroll') then
          for _,c in ipairs(rerollChoices(s, p, p.stage=='rerolls' and 'attack' or 'defence')) do add({type='reroll', ability=c.ability, die=c.die, by=c.by}) end
          add({type='reroll'})
        end
      elseif p.stage=='surges' then
        if wants('surges') then
          local f = s.figures[p.attacker]
          for _,sp in ipairs(subsets(T.surgeAbilities(f, p.weapon, p), p.result.surge, strainRoom(f))) do add({type='surges', spend=sp}) end
        end
      elseif p.stage=='cleave' then
        if wants('cleave') then
          for _,tid in ipairs(cleaveChoices(s, p)) do add({type='cleave', target=tid}) end
          add({type='cleave'})
        end
      end
    elseif p.kind=='order' then
      -- An order or an interrupt: move with p.mp movement points, or (p.attack) attack, only p.only if given, paying
      -- p.strain; p.thenAttack (Executor): the attack comes after the move.
      if wants('ordered') then
        local m = s.figures[p.figure]
        if not m.conditions.stunned then
          if (p.mp or 0)>0 then for _,d in ipairs(T.reachList(s, p.figure, p.mp)) do add({type='ordered', to=d.key}) end end
          if p.attack and strainRoom(m)>=(p.strain or 0) then
            local cs = {}
            for _,c in ipairs(T.attackChoices(s, p.figure, p.weapon)) do
              if (not p.only or c.target==p.only) and (not p.allowed or p.allowed[c.target]) then cs[#cs+1] = c end
            end
            addAttacks(add, {type='ordered'}, m, cs)
          end
        end
        add({type='ordered'})
      end
    elseif p.kind=='followAttack' then
      if wants('followAttack') then
        local f = s.figures[p.figure]
        local w = p.weapon or f.unit.attack
        if not (s.active.did.attack and not T.attacksAgain(f) and not p.second) and not f.conditions.stunned then
          local cs = {}
          for _,c in ipairs(T.attackChoices(s, p.figure, w)) do
            if ((not p.melee) or w.type=='melee') and not (p.exclude and p.exclude[c.target]) and (not p.allowed or p.allowed[c.target]) then cs[#cs+1] = c end
          end
          addAttacks(add, {type='followAttack'}, f, cs, w)
        end
        add({type='followAttack'})
      end
    elseif p.kind=='push' then
      if wants('push') then
        for _,k in ipairs(T.pushSquares(s, s.figures[p.figure], p.spaces or 1)) do add({type='push', to=k}) end
        add({type='push'})
      end
    elseif p.kind=='place' then
      if wants('place') then
        for _,d in ipairs(T.placements(s, s.figures[p.figure], p.radius or 3)) do add({type='place', to=d.key}) end
      end
    elseif p.kind=='window' then
      if p.prompts and #p.prompts>0 then
        if wants('choose') then for _,opt in ipairs(p.prompts[1].options) do add({type='choose', option=opt}) end end
      elseif wants('card') then
        local cs, mandatory = T.windowCards(s, p)
        for _,c in ipairs(cs) do c.type = 'card'; add(c) end
        if not mandatory then add({type='card'}) end
      end
    elseif p.kind=='endOfRound' then
      if wants('endOfRound') then
        for _,id in ipairs(selfDestructors(s, p.decided)) do add({type='endOfRound', figure=id}) end
        add({type='endOfRound'})
      end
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
  if f.incapacitated and f.incapacitated.only=='move' then
    -- Incapacitated: its one action may only be a move (with what movement points it has, and strain for more).
    if wants('move') and a.actions>0 then for _,d in ipairs(T.reachList(s, f.id, a.mp+stat(f, 'speed'))) do add({type='move', to=d.key}) end end
    if wants('strain') and isHero(f) and a.strainMP<2 and f.strain<stat(f, 'endurance') then add({type='strain'}) end
    if wants('spend') and a.mp>0 then for _,d in ipairs(T.reachList(s, f.id, a.mp)) do add({type='spend', to=d.key}) end end
    add({type='end'})
    return out
  end
  local stunned = f.conditions.stunned
  -- Stunned: no attacks and no leaving its square of its own accord. Tripod: no leaving after attacking, no attacking
  -- after leaving. Massive: no more moving after stopping on figures.
  local tripod = ability(f, 'tripod')
  local mayMove = not stunned and not a.did.massiveStop and not (tripod and a.did.attack)
  local mayAttack = not stunned and (not a.did.attack or T.attacksAgain(f)) and not (tripod and a.did.moved)
  if a.actions>0 then
    if wants('move') and mayMove then
      for _,d in ipairs(T.reachList(s, f.id, a.mp+stat(f, 'speed'))) do add({type='move', to=d.key}) end
    end
    if wants('attack') and mayAttack then
      local precise = ability(f, 'precise-strike') and f.unit.attack.type=='melee' and strainRoom(f)>=2 and not a.did['precise-strike']
      local ambush = ability(f, 'ambush') and strainRoom(f)>=1
      for _,c in ipairs(T.attackChoices(s, f.id)) do
        addAttacks(add, {type='attack'}, f, {c})
        -- Ambush: 1 strain, at a figure that has no line of sight to it (with Execute, 1 more to strip white dice).
        if ambush and s.figures[c.target] and not T.sight(s, c.target, f.id) then
          add({type='attack', target=c.target, space=c.space, with='ambush'})
          if T.holds(f, 'execute') and T.cardReady(s, f.id, 'execute') and strainRoom(f)>=2 then add({type='attack', target=c.target, space=c.space, with='ambush-execute'}) end
        end
        if precise then
          local seen = {}
          for i,colour in ipairs(T.thing(s, c.target).unit.defence) do
            if not seen[colour] then seen[colour] = true; add({type='attack', target=c.target, space=c.space, with='precise-strike', remove=i}) end
          end
        end
      end
    end
    if wants('attack') and mayAttack then for _,o in ipairs(T.attackVariants(s, f)) do add(o) end end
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
        if t.active and mayInteract(s, f, id, t.kind) and nextToSquare(s, f, t.x, t.y) and not T.testFor(s, f, id) then add({type='interact', target=id}) end
      end
      for _,o in ipairs(T.testChoices(s, f)) do add(o) end
    end
    if wants('rest') and isHero(f) then add({type='rest'}) end
    if wants('recover') then
      for _,c in ipairs(RECOVERABLE) do if f.conditions[c] and not a.did['special:discard-'..c] then add({type='recover', condition=c}) end end
    end
    if wants('special') then
      for _,ab in ipairs(f.unit.abilities or {}) do
        if ab.action and ab.implemented and not a.did['special:'..ab.id] and a.actions>=(ab.actions or 1)
          and (ab.effect=='charge' or strainRoom(f)>=(ab.strain or 0) or not isHero(f)) then
          if ab.effect=='brutality' or ab.effect=='saber-strike' then
            if mayAttack then add({type='special', ability=ab.id}) end
          elseif ab.effect=='get-into-position' then
            add({type='special', ability=ab.id})
          elseif ab.effect=='force-choke' then
            for _,id in ipairs(s.order) do
              local o = s.figures[id]
              if o.alive and T.hostile(o, f) and not o.incapacitated and T.sight(s, f.id, id) then add({type='special', ability=ab.id, target=id}) end
            end
          elseif ab.effect=='slam' then
            for _,id in ipairs(s.order) do
              local o = s.figures[id]
              if o.alive and T.hostile(o, f) and not o.incapacitated and T.adjacent(s, f.id, id) then add({type='special', ability=ab.id, target=id}) end
            end
          elseif ab.effect=='generals-orders' then
            local others = {}
            for _,id in ipairs(s.order) do local o = s.figures[id]; if o.alive and id~=f.id and o.side==f.side then others[#others+1] = id end end
            for i,id in ipairs(others) do
              add({type='special', ability=ab.id, target=id})
              for j=i+1,#others do add({type='special', ability=ab.id, target=id, target2=others[j]}) end
            end
          elseif ab.effect=='order' then
            for _,id in ipairs(s.order) do
              local o = s.figures[id]
              if o.alive and id~=f.id and o.side==f.side then
                local d = T.distance(s, f.id, id)
                if (d and d<=(ab.range or 2)) or (ab.id=='command' and T.holds(f, 'airOfCommand') and T.sight(s, f.id, id)) then
                  add({type='special', ability=ab.id, target=id})
                end
              end
            end
          elseif ab.effect=='charge' then
            if mayMove and strainRoom(f)>=(ab.strain or 0) then
              add({type='special', ability=ab.id})
              for _,d in ipairs(T.reachList(s, f.id, stat(f, 'speed'))) do add({type='special', ability=ab.id, to=d.key}) end
            end
          elseif ab.effect=='pounce' then
            if not stunned then
              for _,d in ipairs(placements(s, f, ab.range or 3)) do add({type='special', ability=ab.id, to=d.key}) end
            end
          end
        end
      end
    end
  end
  if wants('card') then for _,c in ipairs(T.activationCards(s, a, f, mayMove, mayAttack)) do c.type = 'card'; add(c) end end
  if wants('strain') and isHero(f) and mayMove and a.strainMP<2 and f.strain<stat(f, 'endurance') then add({type='strain'}) end
  if wants('spend') and a.mp>0 and mayMove then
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
  moveTo(s, f, dest, 'move')
  afterAction(s, f)
end
APPLY.spend = function(s, o)
  local a = s.active
  local f = s.figures[a.figure]
  local dest = T.reach(s, f.id, a.mp)[o.to]
  a.mp = a.mp-dest.cost
  moveTo(s, f, dest, 'spend')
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
  local f, t = s.figures[a.figure], T.thing(s, o.target)
  a.actions = a.actions-1; a.did.attack = true
  local ctx = {after='action', by=f.id, pool=o.pool}
  if o.with=='precise-strike' then
    T.sufferStrain(s, f, 2, 'precise-strike'); a.did['precise-strike'] = true; ctx.remove = o.remove
  elseif o.with=='ambush' or o.with=='ambush-execute' then
    T.sufferStrain(s, f, 1, 'ambush'); ctx.pierce = 2
    if o.with=='ambush-execute' then T.sufferStrain(s, f, 1, 'execute'); T.spendCard(s, f.id, 'execute'); ctx.removeWhite = true end
  elseif o.with=='target-acquired' then
    T.sufferStrain(s, f, 1, 'targetAcquired'); T.spendCard(s, f.id, 'targetAcquired'); ctx.accuracy = 2
  elseif o.with=='trick-shot' then
    T.sufferStrain(s, f, 1, 'trickShot')
  end
  beginAttack(s, f, t, o.space, random, ctx)
end
APPLY.reroll = function(s, o, random)
  local p = s.pending
  if o.ability then
    local side = p.stage=='rerolls' and 'attack' or 'defence'
    local r = REROLLS[o.ability] or {}
    local who = T.thing(s, side=='attack' and p.attacker or p.target)
    if r.strain then T.sufferStrain(s, who, r.strain, o.ability) end
    if o.ability=='forceAdept' then T.sufferStrain(s, s.figures[o.by], 1, 'forceAdept') end
    if o.ability=='assaultArmor' then T.spendCard(s, 'imperial', 'assaultArmor') end
    local die = p.rolls[side][o.die]
    local again = T.rollPool({die.colour}, random)[1]
    p.rolls[side][o.die] = again
    p.rerolled[side][o.die] = true; p.used[o.ability] = true
    log(s, {event='reroll', figure=who.id, ability=o.ability, colour=die.colour, was=die.face, face=again.face})
  else
    if p.stage=='rerolls' then p.stage = 'defenceRerolls' else p.stage, p.windowIndex = 'modify', 1 end
  end
  continueAttack(s)
end
APPLY.surges = function(s, o) resolveAttack(s, o.spend) end
APPLY.cleave = function(s, o)
  local p = s.pending
  if o.target then
    T.harm(s, T.thing(s, o.target), p.cleave, 'cleave')
    log(s, {event='cleave', attacker=p.attacker, target=o.target, amount=p.cleave})
    p.hurt = p.hurt or {}
    if s.figures[o.target] then p.hurt[o.target] = true end
  end
  p.stage, p.windowIndex = 'after', 1
  continueAttack(s)
end
APPLY.interact = function(s, o, random)
  local a = s.active
  local f = s.figures[a.figure]
  a.actions = a.actions-1
  if o.option then
    T.applyTest(s, f, o, random)
    a.did.interacted = true
    afterAction(s, f)
    return
  end
  if s.doors[o.target] then
    s.doors[o.target].open = true
    log(s, {event='doorOpened', door=o.target, figure=f.id})
  else
    local token = s.tokens[o.target]
    if token.kind=='crate' then token.active = false end -- taken; the supply card is the campaign's business
    log(s, {event='interact', token=o.target, kind=token.kind, figure=f.id})
  end
  a.did.interacted = true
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
  -- After resting: Battle Meditation (the resting hero), then Exploit Weakness (the Empire).
  if T.openWindow(s, 'rest', {sides={f.side, opposite(f.side)}, figure=f.id}) then return end
  afterAction(s, f)
end
APPLY.recover = function(s, o)
  local a = s.active
  local f = s.figures[a.figure]
  a.actions = a.actions-1
  if SPECIAL_DISCARD[o.condition] then a.did['special:discard-'..o.condition] = true end
  f.conditions[o.condition] = nil
  log(s, {event='recover', figure=f.id, condition=o.condition})
  afterAction(s, f)
end
-- Special actions, once each an activation (Actions):
--   Order / Executive Order: another friendly figure within 2 spaces may interrupt to move (gaining movement points
--   equal to its speed; 2 in a skirmish), or, with Executive Order, to attack (outside its activation, so not counted
--   against its own attack).
--   Charge: pay the strain, move with movement points equal to speed (spent at once), then may make a melee attack.
--   Pounce: place the figure within 3 spaces, then it may attack.
--   Command: as Executive Order, within 3 spaces, for 2 strain. General's Orders: up to two other friendly figures may
--   each interrupt to move. Brutality: two attacks at different targets. Saber Strike: a melee attack with a red and a
--   yellow die and Pierce 3. Force Choke: a hostile figure in sight suffers 2 damage and 1 strain. Get Into Position
--   (both actions): 4 movement points and Focus. Slam: a red die's damage to a hostile figure next to it, not reduced
--   by block; a small one may then be pushed 1 space.
APPLY.special = function(s, o, random)
  local a = s.active
  local f = s.figures[a.figure]
  local ab = ability(f, o.ability)
  a.actions = a.actions-(ab.actions or 1); a.did['special:'..o.ability] = true
  log(s, {event='special', figure=f.id, ability=o.ability, target=o.target, target2=o.target2, to=o.to})
  if ab.effect=='order' then
    local m = s.figures[o.target]
    if ab.strain then T.sufferStrain(s, f, ab.strain, o.ability) end
    s.pending = {kind='order', by=f.id, figure=o.target, mp=s.mode=='skirmish' and 2 or stat(m, 'speed'), attack=ab.id=='executive-order' or ab.attack==true}
    if ab.id=='command' and T.holds(f, 'mobileTactician') then a.mp = a.mp+2 end
  elseif ab.effect=='generals-orders' then
    for _,id in ipairs({o.target, o.target2}) do
      T.interrupt(s, {kind='order', by=f.id, figure=id, mp=stat(s.figures[id], 'speed'), ability='generals-orders'})
    end
    afterAction(s, f)
  elseif ab.effect=='brutality' then
    s.pending = {kind='followAttack', by=f.id, figure=f.id, left=2}
  elseif ab.effect=='saber-strike' then
    s.pending = {kind='followAttack', by=f.id, figure=f.id, melee=true,
      weapon={type='melee', dice={'red', 'yellow'}, pierce=3, surges=f.unit.attack.surges}}
  elseif ab.effect=='force-choke' then
    local t = s.figures[o.target]
    T.harm(s, t, 2, 'force-choke'); T.sufferStrain(s, t, 1, 'force-choke')
    afterAction(s, f)
  elseif ab.effect=='get-into-position' then
    a.mp = a.mp+4; f.conditions.focused = true
    afterAction(s, f)
  elseif ab.effect=='slam' then
    local t = s.figures[o.target]
    local roll = T.rollPool({'red'}, random)
    local n = T.totals(roll).damage
    log(s, {event='slam', figure=f.id, target=t.id, roll=roll, damage=n})
    T.harm(s, t, n, 'slam')
    if t.alive and t.w==1 and t.h==1 and #pushSquares(s, t)>0 then s.pending = {kind='push', by=f.id, figure=t.id}
    else afterAction(s, f) end
  elseif ab.effect=='charge' then
    if ab.strain then T.sufferStrain(s, f, ab.strain, o.ability) end
    if o.to then moveTo(s, f, T.reach(s, f.id, stat(f, 'speed'))[o.to], 'charge') end
    s.pending = {kind='followAttack', by=f.id, figure=f.id, melee=true, charge=true}
  elseif ab.effect=='pounce' then
    local x, y, w, h = T.parsePos(o.to)
    f.x, f.y, f.w, f.h = x, y, w, h
    log(s, {event='placed', figure=f.id, to=o.to})
    s.pending = {kind='followAttack', by=f.id, figure=f.id}
  end
end
APPLY.ordered = function(s, o, random)
  local p = s.pending
  s.pending = nil
  local m = s.figures[p.figure]
  if p.ability and (o.to or o.target) then markUsed(s, m.id, p.ability) end
  if p.card and (o.to or o.target) then T.spendCard(s, p.cardOwner or m.id, p.card) end
  if o.to then
    if p.strainOnMove then T.sufferStrain(s, m, p.strainOnMove, p.card or p.ability) end
    moveTo(s, m, T.reach(s, m.id, p.mp)[o.to], 'ordered')
  elseif o.target then
    if p.strain then T.sufferStrain(s, m, p.strain, p.ability) end
    local ctx = {after='order', by=p.by, pool=o.pool, weapon=p.weapon, stunAfter=p.stunAfter, noDefence=p.noDefence}
    if p.ability=='quick-draw' and T.holds(m, 'cheapShot') then ctx.damage = 1; ctx.extraSurges = {{cost=1, stun=true, ability='cheapShot'}} end
    beginAttack(s, m, T.thing(s, o.target), o.space, random, ctx)
    return
  end
  if p.stunAfter and m.alive then m.conditions.stunned = true end
  if p.thenAttack then
    s.pending = {kind='order', by=p.by, figure=p.figure, mp=0, attack=true, interrupt=p.interrupt}
    return
  end
  afterAction(s, s.figures[p.by])
end
APPLY.push = function(s, o)
  local p = s.pending
  s.pending = nil
  local m = s.figures[p.figure]
  if o.to then
    local x, y = T.parsePos(o.to)
    m.x, m.y = x, y
    log(s, {event='pushed', by=p.by, figures={m.id}, to=o.to})
  end
  if p.hurtAfter and m.alive then T.harm(s, m, p.hurtAfter, p.card or 'push') end
  afterAction(s, s.figures[p.by])
end
-- Placing a figure (Decoy): then it is focused and may attack.
APPLY.place = function(s, o)
  local p = s.pending
  s.pending = nil
  local m = s.figures[p.figure]
  local x, y, w, h = T.parsePos(o.to)
  m.x, m.y, m.w, m.h = x, y, w, h
  log(s, {event='placed', figure=m.id, to=o.to, card=p.card})
  if p.focus then m.conditions.focused = true end
  if p.thenAttack then T.interrupt(s, {kind='order', by=m.id, figure=m.id, mp=0, attack=true}) end
end
APPLY.card = function(s, o, random) T.applyCard(s, o, random) end
APPLY.choose = function(s, o, random) T.applyChoice(s, o, random) end
APPLY.followAttack = function(s, o, random)
  local p = s.pending
  s.pending = nil
  local f = s.figures[p.figure]
  if o.target then
    s.active.did.attack = true
    beginAttack(s, f, T.thing(s, o.target), o.space, random, {after=p.left and 'brutality' or 'special', by=f.id, pool=o.pool,
      weapon=p.weapon, left=p.left and p.left-1, exclude=p.exclude, allowed=p.allowed, charge=p.charge})
    return
  end
  if p.charge then T.rampage(s, f) end
  afterAction(s, f)
end
-- Self-Destruct: roll a red die; every figure next to the droid suffers that much damage (not an attack, so block does
-- not help), then the droid is defeated.
APPLY.endOfRound = function(s, o, random)
  local p = s.pending
  if o.figure then
    local f = s.figures[o.figure]
    p.decided[o.figure] = true
    local roll = T.rollPool({'red'}, random)
    local n = T.totals(roll).damage
    log(s, {event='selfDestruct', figure=f.id, roll=roll, damage=n})
    local near = {}
    for _,id in ipairs(s.order) do
      local x = s.figures[id]
      if x.alive and id~=f.id and T.adjacent(s, id, f.id) then near[#near+1] = x end
    end
    for _,x in ipairs(near) do T.harm(s, x, n, 'self-destruct') end
    if f.alive then T.harm(s, f, stat(f, 'health')-f.damage, 'self-destruct') end
    if #selfDestructors(s, p.decided)>0 then return end
  end
  finishRound(s)
end
APPLY['end'] = function(s) endFigure(s) end

-- Make a choice. Returns true, or false and the reason it was refused.
function T.act(s, choice, opts)
  if type(choice)~='table' or type(choice.type)~='string' then return false, 'no choice given' end
  if not APPLY[choice.type] then return false, 'unknown choice '..choice.type end
  local k = T.actionKey(choice)
  local chosen = nil
  for _,o in ipairs(T.options(s, choice.type)) do if o.key==k then chosen = o break end end
  if not chosen then return false, 'not a legal choice now: '..k end
  currentOpts = opts or {}
  APPLY[chosen.type](s, chosen, currentOpts.random or math.random)
  -- Interrupts resolve in turn; then a figure defeated during its own activation (by an interrupt, Sentinel, a
  -- reaction or its own costs) has that activation end at once (Rules Reference, Defeated).
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if (f.immune or f.incapacitated) and next(f.conditions) then f.conditions = {} end
  end
  while true do
    popInterrupt(s)
    if s.pending then break end
    local a = s.active
    if a and a.figure and not s.figures[a.figure].alive then endFigure(s) else break end
  end
  currentOpts = {}
  return true
end

-- Attribute tests (Attribute Tests). Figure id tests attribute ('strength', 'insight' or 'tech'), needing need
-- successes; each surge rolled is a success. A hero rolls the dice under that attribute on its sheet
-- (unit.attributes), a focused hero adds a green die and loses focus; an elite figure has one success, a regular one
-- none. subject, if given, names what is being tested (a terminal, say): a failed test leaves its successes there as
-- strain tokens, and the next test of that subject adds them. Returns passed, successes.
function T.test(s, id, attribute, need, random, subject)
  local f = s.figures[id]
  need = need or 1
  local got, roll = 0, {}
  if isHero(f) then
    local dice = f.unit.attributes and f.unit.attributes[attribute]
    assert(dice, f.id..' has no '..tostring(attribute)..' dice on record')
    local pool = {}
    for i,c in ipairs(dice) do pool[i] = c end
    if f.conditions.focused then pool[#pool+1] = 'green'; f.conditions.focused = nil end
    -- Force Adept: exhaust on a strength or tech test to add a blue die (used whenever it is ready).
    if (attribute=='strength' or attribute=='tech') and T.holds(f, 'forceAdept') and T.cardReady(s, f.id, 'forceAdept') then
      pool[#pool+1] = 'blue'; T.spendCard(s, f.id, 'forceAdept')
    end
    roll = T.rollPool(pool, random or math.random)
    got = T.totals(roll).surge
    -- Smuggler's Luck: exhaust to reroll the dice that missed, when the test would fail (used whenever it is ready).
    if got<need and T.holds(f, 'smugglersLuck') and T.cardReady(s, f.id, 'smugglersLuck') then
      T.spendCard(s, f.id, 'smugglersLuck')
      for i,r in ipairs(roll) do
        if (T.DICE[r.colour].faces[r.face].surge or 0)==0 then roll[i] = T.rollPool({r.colour}, random or math.random)[1] end
      end
      got = T.totals(roll).surge
    end
  elseif f.unit.elite then
    got = 1
  end
  s.testTokens = s.testTokens or {}
  if subject then got = got+(s.testTokens[subject] or 0); s.testTokens[subject] = nil end
  local passed = got>=need
  if not passed and subject and got>0 then s.testTokens[subject] = got end
  log(s, {event='test', figure=id, attribute=attribute, need=need, roll=roll, successes=got, passed=passed, subject=subject})
  return passed, got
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
  local cost = u.cost or 0
  -- Endless Ranks: a Trooper costs 1 less to deploy.
  if (spec.side or 'imperial')=='imperial' and s.imperialCards and s.imperialCards.endlessRanks then
    for _,tr in ipairs(u.traits or {}) do if tr=='trooper' then cost = math.max(0, cost-1) end end
  end
  if spec.pay and (s.threat or 0)<cost then return nil, 'not enough threat' end
  local size = u.size or {1, 1}
  local figures, taken = {}, {}
  for i,id in ipairs(ids) do
    local spot = nearest(s, at[1], at[2], size[1], size[2], taken)[1]
    if not spot then return nil, 'no room near '..key(at[1], at[2]) end
    taken[#taken+1] = spot
    figures[i] = {id=id, at={spot.x, spot.y}}
  end
  if spec.pay then s.threat = s.threat-cost end
  local g = T.addGroup(s, {id=spec.id, side=spec.side or 'imperial', unit=u, activations=spec.activations, figures=figures})
  -- A deployed card goes on the table ready (Deployment), so a group deployed mid-round may activate this round.
  log(s, {event='deployed', group=spec.id, figures=ids, cost=spec.pay and cost or 0})
  return g
end

-- Reinforce a group (D3, D4): one of its defeated figures comes back, whole and with no conditions, on the free square
-- nearest opts.point or opts.at; opts.pay spends the unit's reinforcement cost. A group never grows past its starting
-- size, so a group with nobody defeated cannot be reinforced. Returns the figure's id, or nil and why.
function T.reinforce(s, gid, opts)
  opts = opts or {}
  local g = s.groups[gid]
  if not g then return nil, 'no such group' end
  local back = nil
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
        local free = T.figureHas(f, 'mobile') or T.figureHas(f, 'massive')
        if (here.terrain=='blocking' or here.terrain=='impassable') and not free then return id..' stands on '..here.terrain..' terrain at '..k end
        if seen[k] then return id..' shares '..k..' with '..seen[k] end
        seen[k] = id
      end
      if f.damage<0 or f.damage>stat(f, 'health') or (f.damage==stat(f, 'health') and not f.incapacitated) then return id..' has impossible damage '..f.damage end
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
    if g.used<1 and not a.extra then return 'group '..a.group..' is active but its card is not exhausted' end
    if g.side~=s.turn then return 'group '..a.group..' is active on the wrong side' end
    if a.figure then
      local f = s.figures[a.figure]
      -- While an interrupt is still resolving, a defeated active figure waits for it to finish before its activation ends.
      if not f or (not f.alive and not s.pending) then return 'the active figure is not on the map' end
      if f.group~=a.group then return 'the active figure is not in the active group' end
      if a.actions<0 or a.actions>ACTIONS then return 'impossible actions left '..a.actions end
      if a.mp<0 then return 'negative movement points' end
      if a.strainMP<0 or a.strainMP>2 then return 'too much strain for movement' end
    end
  elseif s.pending and s.pending.kind~='endOfRound' and s.pending.kind~='window' and not s.pending.interrupt then return 'a choice is pending with no one active'
  end
  if s.round<1 then return 'impossible round' end
  return nil
end

-- Class cards ------------------------------------------------------------------------------------------------------
-- The hero class cards a hero holds (its group's or figure's cards=, the campaign record's classCards), the Empire's
-- class cards (T.new imperialCards=) and the deployment card each Imperial attachment sits on (T.new
-- attachments={[card]=unitId}). Card data and summaries: IATactics.CLASS_CARDS (units.lua). Exhausted cards are readied
-- in the status phase (s.exhausted); depleted ones stay spent for the mission (s.depleted). Choices are 'card' choices:
--   in an attack, three windows ('declare' before the roll, 'modify' once the dice are in, 'after' once it resolves),
--   each for the attacker's side and then the other side; {type='card'} with no card passes;
--   in an activation, the active figure's cards (some cost an action and are once an activation, as special actions);
--   at the end of a round, the end of an Imperial Trooper's activation, and after a hero rests ('window' pendings).
-- Cards that cost nothing and only help are used whenever they apply: Execute's strain, Defensive Stance's focus,
-- Jeswandi Training, Arc Blasters' tests, Rampage, Failsafe (with the threat), Force Adept's test die, Smuggler's Luck.
-- UNSURE, simplified: "move N spaces" is N movement points; Gunslinger's other pistols and the supply deck cards
-- (Smuggler's Luck's swap, Supply Network) are logged for the campaign, as tactics knows no items or decks.
local CC = T.CLASS_CARDS or {}
for k,u in pairs(T.UNITS) do if u.id==nil then u.id = k end end
T.placements = placements
-- Squares a small figure may be pushed into, up to n spaces from where it stands (Slam 1, Force Throw 3): steps a
-- figure could take, through other figures but ending on an empty square.
function T.pushSquares(s, m, n)
  n = n or 1
  local occ = T.occupancy(s)
  local start = key(m.x, m.y)
  local dist, queue, head = {[start]=0}, {{m.x, m.y}}, 1
  while head<=#queue do
    local sq = queue[head]; head = head+1
    local d = dist[key(sq[1], sq[2])]
    if d<n then
      for _,dir in ipairs(T.DIRECTIONS) do
        local x, y = sq[1]+dir[1], sq[2]+dir[2]
        local k = key(x, y)
        local here = s.map.squares[k]
        if dist[k]==nil and here and here.terrain~='blocking' and here.terrain~='impassable' and T.canStep(s, sq[1], sq[2], dir[1], dir[2], 'move') then
          dist[k] = d+1; queue[#queue+1] = {x, y}
        end
      end
    end
  end
  local out = {}
  for k,d in pairs(dist) do if d>0 and not occ[k] then out[#out+1] = k end end
  table.sort(out)
  return out
end

local function imperialHas(s, card) return s.imperialCards~=nil and s.imperialCards[card]==true end
function T.holds(f, card) return (f.cards~=nil and f.cards[card]==true) or (f.attached~=nil and f.attached[card]==true) end
function T.cardReady(s, owner, card)
  local k = owner..':'..card
  return not (s.exhausted and s.exhausted[k]) and not (s.depleted and s.depleted[k])
end
function T.spendCard(s, owner, card)
  local c = CC[card] or {}
  local k = owner..':'..card
  if c.exhaust then s.exhausted = s.exhausted or {}; s.exhausted[k] = true end
  if c.deplete then s.depleted = s.depleted or {}; s.depleted[k] = true end
  log(s, {event='card', card=card, owner=owner})
end

-- A figure's attachments, and the numbers its cards change (health, endurance, speed), set as it comes on the map.
function T.cardSetup(s, f)
  f.attached = nil
  if f.side=='imperial' and s.imperialCards then
    for card in pairs(s.imperialCards) do
      local c = CC[card]
      if c and c.attach and s.attachments and s.attachments[card]==f.unit.id then
        local ok = c.only==nil
        for _,tr in ipairs(c.only or {}) do if hasTrait(f, tr) then ok = true end end
        if ok then f.attached = f.attached or {}; f.attached[card] = true end
      end
    end
  end
  local m = {health=0, endurance=0, speed=0}
  local function has(c) return T.holds(f, c) end
  if has('rebelElite') then m.health = m.health+3; m.endurance = m.endurance+1 end
  if has('unstoppable') then m.endurance = m.endurance+1; m.speed = m.speed+1 end
  if has('artOfMovement') then m.speed = m.speed+1 end
  if has('airOfCommand') then m.health = m.health+2 end
  if has('jeswandiTraining') then m.health = m.health+2 end
  if has('assaultArmor') then m.health = m.health+2 end
  -- Reward cards for fewer than four heroes (Campaign Setup): Legendary +10 health, Heroic +3.
  if has('legendary') then m.health = m.health+10 end
  if has('heroic') then m.health = m.health+3 end
  if f.side=='imperial' and imperialHas(s, 'superiorAugments') and f.attached then m.speed = m.speed+1 end
  if f.side=='imperial' and imperialHas(s, 'technicalSupport') and hasTrait(f, 'droid') then m.speed = m.speed+1 end
  f.mods = m
  if has('jetpacks') then f.extraKeywords = {mobile=true} end
end

-- Passive effects on an attack's results (in modifiers): what the windows added (p.boost), conversions (Military
-- Efficiency, Roll With It), Unstoppable, Superior Positioning, Defensive Stance, Combat Veterans, Superior Augments,
-- Shock Troopers, No Quarter, Oppression, Savage Weaponry's Pierce.
function T.cardModifiers(s, p, f, t, r)
  local b = p.boost or {}
  r.damage = r.damage+(b.damage or 0); r.accuracy = r.accuracy+(b.accuracy or 0); r.surge = r.surge+(b.surge or 0)
  r.pierce = (r.pierce or 0)+(b.pierce or 0); r.block = r.block+(b.block or 0); r.evade = r.evade+(b.evade or 0)
  local cv = p.convert or {}
  if (cv.damage or 0)>0 then local n = math.min(cv.damage, r.damage); r.damage = r.damage-n; r.surge = r.surge+n end
  if (cv.block or 0)>0 then local n = math.min(cv.block, r.block); r.block = r.block-n; r.evade = r.evade+n end
  local tf = (not t.object) and t or nil
  if T.holds(f, 'unstoppable') and f.wounded then r.damage = r.damage+2 end
  if tf and T.holds(tf, 'superiorPositioning') and tf.conditions.focused then r.block = r.block+1 end
  if tf and T.holds(tf, 'defensiveStance') and p.used and p.used.foresight then r.block = r.block+1 end
  if T.holds(f, 'combatVeterans') then r.accuracy = r.accuracy+2; r.damage = r.damage+1 end
  if tf and T.holds(tf, 'combatVeterans') then r.block = r.block+1 end
  if f.side=='imperial' and imperialHas(s, 'superiorAugments') and f.attached then r.damage = r.damage+1 end
  if f.side=='imperial' and imperialHas(s, 'shockTroopers') and hasTrait(f, 'trooper') and tf and (p.distance or 99)<=2 then r.surge = r.surge+1 end
  if f.side=='imperial' and imperialHas(s, 'noQuarter') and tf and isHero(tf) and tf.strain>=2 then r.surge = r.surge+1 end
  if f.side=='rebel' and isHero(f) and imperialHas(s, 'oppression') and f.strain>=2 then r.evade = r.evade+1 end
  if T.holds(f, 'savageWeaponry') then r.pierce = r.pierce+1 end
end

local function holders(s, side, card)
  local out = {}
  for _,id in ipairs(s.order) do local g = s.figures[id]; if g.alive and g.side==side and T.holds(g, card) then out[#out+1] = g end end
  return out
end
-- Brutal Cleave: hostile figures and objects next to the first target that the attacker can attack now.
local function brutalTargets(s, f, t)
  local out = {}
  for _,c in ipairs(T.attackChoices(s, f.id)) do
    if c.target~=t.id and T.adjacent(s, c.target, t.id) then out[c.target] = true end
  end
  return out
end

-- The card uses open to `side` in the attack's current window.
function T.attackCards(s, p, side)
  local out = {}
  local f, t = s.figures[p.attacker], T.thing(s, p.target)
  local tf = (not t.object) and t or nil
  local w = p.weapon or f.unit.attack
  local used = p.cardUsed or {}
  local function add(o) out[#out+1] = o end
  local attacking = side==f.side
  if p.stage=='declare' then
    if attacking then
      if T.holds(f, 'trenchFighter') and T.cardReady(s, f.id, 'trenchFighter') and tf and (p.distance or 99)<=3 then add({card='trenchFighter', figure=f.id}) end
      if T.holds(f, 'viciousStrike') and not used.viciousStrike and w.type=='melee' and strainRoom(f)>=1 then add({card='viciousStrike', figure=f.id}) end
      if T.holds(f, 'weaponExpert') and not used.weaponExpert and strainRoom(f)>=1 then add({card='weaponExpert', figure=f.id}) end
      if T.holds(f, 'gunslinger') and T.cardReady(s, f.id, 'gunslinger') and hasWeaponTrait(f, 'pistol') and strainRoom(f)>=1 then add({card='gunslinger', figure=f.id}) end
      for _,g in ipairs(holders(s, f.side, 'calledShot')) do
        if not used.calledShot and T.cardReady(s, g.id, 'calledShot') and (g.id==f.id or T.sight(s, g.id, t.id, p.space)) then add({card='calledShot', figure=g.id}) end
      end
      for _,g in ipairs(holders(s, f.side, 'forTheCause')) do
        if g.id~=f.id and not f.conditions.focused and T.cardReady(s, g.id, 'forTheCause') and strainRoom(g)>=1 then
          local d = T.distance(s, g.id, f.id)
          if d and d<=3 then add({card='forTheCause', figure=g.id}) end
        end
      end
      if T.holds(f, 'experimentalArms') and not used.experimentalArms then add({card='experimentalArms', figure=f.id}) end
      if f.side=='imperial' then
        if imperialHas(s, 'showOfForce') and T.cardReady(s, 'imperial', 'showOfForce') and not f.conditions.focused then add({card='showOfForce'}) end
        if imperialHas(s, 'executioner') and T.cardReady(s, 'imperial', 'executioner') and tf and isHero(tf) and tf.strain>0 and (s.threat or 0)>=1 then add({card='executioner'}) end
        if imperialHas(s, 'shockAndAwe') and not used.shockAndAwe and ((s.cardTokens or {}).shockAndAwe or 0)>0 then add({card='shockAndAwe'}) end
        if imperialHas(s, 'adaptiveWeapons') and not used.adaptiveWeapons then
          for i,c in ipairs(p.pool) do for _,col in ipairs(COLOURS) do if col~=c then add({card='adaptiveWeapons', die=i, colour=col}) end end end
        end
      end
    else
      if tf and tf.side==side then
        if T.holds(tf, 'takeCover') and T.cardReady(s, tf.id, 'takeCover') and strainRoom(tf)>=1 then add({card='takeCover', figure=tf.id}) end
        if T.holds(tf, 'rollWithIt') and not used.rollWithIt and strainRoom(tf)>=1 then add({card='rollWithIt', figure=tf.id}) end
        for _,g in ipairs(holders(s, side, 'wookieeLoyalty')) do
          if not used.wookieeLoyalty and T.cardReady(s, g.id, 'wookieeLoyalty') and (g.id==tf.id or T.adjacent(s, g.id, tf.id)) then add({card='wookieeLoyalty', figure=g.id}) end
        end
        if T.holds(tf, 'decoy') and T.cardReady(s, tf.id, 'decoy') and not p.decoy then add({card='decoy', figure=tf.id}) end
      end
      if side=='imperial' and f.side=='rebel' and imperialHas(s, 'preyUponDoubt') and T.cardReady(s, 'imperial', 'preyUponDoubt') then add({card='preyUponDoubt'}) end
    end
  elseif p.stage=='modify' then
    local atk, def = T.totals(p.rolls.attack), T.totals(p.rolls.defence)
    if attacking then
      if T.holds(f, 'militaryEfficiency') and T.cardReady(s, f.id, 'militaryEfficiency') and atk.damage>0 then add({card='militaryEfficiency', figure=f.id}) end
      if f.side=='imperial' and imperialHas(s, 'heavyPressure') and T.cardReady(s, 'imperial', 'heavyPressure') and tf and isHero(tf) and not p.heavy then add({card='heavyPressure'}) end
    elseif tf and tf.side==side then
      if T.holds(tf, 'militaryEfficiency') and T.cardReady(s, tf.id, 'militaryEfficiency') and def.block>0 then add({card='militaryEfficiency', figure=tf.id}) end
      if p.rollWithIt and not used.rollWithItConvert then
        for n=1,def.block+(p.boost.block or 0) do add({card='rollWithIt', figure=tf.id, option=n}) end
      end
    end
  elseif p.stage=='after' then
    local dealt = p.dealt or 0
    if attacking and f.alive then
      if T.holds(f, 'staggeringBlow') and T.cardReady(s, f.id, 'staggeringBlow') and strainRoom(f)>=1 and tf and tf.alive and dealt>=3 and not tf.conditions.stunned then add({card='staggeringBlow', figure=f.id}) end
      if T.holds(f, 'snapKick') and T.cardReady(s, f.id, 'snapKick') and w.type=='melee' then
        for _,id in ipairs(s.order) do
          local o = s.figures[id]
          if o.alive and T.hostile(o, f) and T.adjacent(s, f.id, id) then add({card='snapKick', figure=f.id, target=id}) end
        end
      end
      if T.holds(f, 'brutalCleave') and T.cardReady(s, f.id, 'brutalCleave') and strainRoom(f)>=1 and w.type=='melee' and next(brutalTargets(s, f, t)) then add({card='brutalCleave', figure=f.id}) end
      if T.holds(f, 'noEscape') and T.cardReady(s, f.id, 'noEscape') and strainRoom(f)>=2 and tf and tf.alive then add({card='noEscape', figure=f.id}) end
      if T.holds(f, 'getCocky') and T.cardReady(s, f.id, 'getCocky') and tf and not tf.alive then
        if f.strain>0 then add({card='getCocky', figure=f.id, option='strain'}) end
        if not f.conditions.focused then add({card='getCocky', figure=f.id, option='focus'}) end
      end
      if T.holds(f, 'suppressiveFire') and T.cardReady(s, f.id, 'suppressiveFire') and strainRoom(f)>=1 and p.havoc and next(p.hurt or {}) then add({card='suppressiveFire', figure=f.id}) end
      if f.side=='imperial' then
        if imperialHas(s, 'sustainedFire') and T.cardReady(s, 'imperial', 'sustainedFire') and not f.conditions.stunned then add({card='sustainedFire'}) end
        if imperialHas(s, 'surgicalStrike') and T.cardReady(s, 'imperial', 'surgicalStrike') and tf and tf.alive then add({card='surgicalStrike'}) end
      end
    elseif tf and tf.side==side and tf.alive then
      if T.holds(tf, 'adrenalineRush') and T.cardReady(s, tf.id, 'adrenalineRush') and dealt>=1 and tf.strain>0 then add({card='adrenalineRush', figure=tf.id}) end
    end
  end
  return out
end

local function attackCardEffect(s, p, o, random)
  local card = o.card
  local f, t = s.figures[p.attacker], T.thing(s, p.target)
  local tf = (not t.object) and t or nil
  local g = o.figure and s.figures[o.figure]
  local owner = o.figure or 'imperial'
  local b = p.boost
  p.cardUsed[card] = true
  local function spend() T.spendCard(s, owner, card) end
  local function strain(n) T.sufferStrain(s, g, n, card) end
  if card=='trenchFighter' then spend(); b.damage = b.damage+2
  elseif card=='viciousStrike' then strain(1); b.damage = b.damage+1; log(s, {event='card', card=card, owner=owner})
  elseif card=='weaponExpert' then strain(1); b.pierce = b.pierce+1; b.accuracy = b.accuracy+2; log(s, {event='card', card=card, owner=owner})
  elseif card=='gunslinger' then strain(1); spend(); b.surge = b.surge+1
  elseif card=='calledShot' then spend(); b.surge = b.surge+1
  elseif card=='forTheCause' then strain(1); spend(); f.conditions.focused = true
  elseif card=='experimentalArms' then b.surge = b.surge+1; p.experimental = true; log(s, {event='card', card=card, owner=owner})
  elseif card=='showOfForce' then spend(); f.conditions.focused = true
  elseif card=='executioner' then s.threat = s.threat-1; spend(); b.damage = b.damage+math.min(3, tf.strain)
  elseif card=='shockAndAwe' then s.cardTokens.shockAndAwe = s.cardTokens.shockAndAwe-1; b.damage = b.damage+1; log(s, {event='card', card=card, owner=owner})
  elseif card=='adaptiveWeapons' then p.pool[o.die] = o.colour; log(s, {event='card', card=card, owner=owner, die=o.die, colour=o.colour})
  elseif card=='takeCover' then strain(1); spend(); p.defencePool[#p.defencePool+1] = 'white'
  elseif card=='rollWithIt' then
    if o.option then
      p.convert = p.convert or {}; p.convert.block = (p.convert.block or 0)+o.option; p.cardUsed.rollWithItConvert = true
    else
      strain(1); b.block = b.block+1; p.rollWithIt = true; log(s, {event='card', card=card, owner=owner})
    end
  elseif card=='wookieeLoyalty' then spend(); b.block = b.block+1
  elseif card=='decoy' then spend(); p.decoy = true
  elseif card=='preyUponDoubt' then spend(); p.prompts[#p.prompts+1] = {side=f.side, card=card, figure=f.id, options={'strain', 'evade'}}
  elseif card=='militaryEfficiency' then
    spend(); p.convert = p.convert or {}
    if g.id==f.id then p.convert.damage = (p.convert.damage or 0)+1 else p.convert.block = (p.convert.block or 0)+1 end
  elseif card=='heavyPressure' then spend(); p.heavy = true
  elseif card=='staggeringBlow' then strain(1); spend(); tf.conditions.stunned = true
  elseif card=='snapKick' then
    spend()
    local roll = T.rollPool({'green'}, random)
    local n = T.totals(roll).damage
    log(s, {event='snapKick', figure=f.id, target=o.target, roll=roll, damage=n})
    T.harm(s, s.figures[o.target], n, card)
  elseif card=='brutalCleave' then
    strain(1); spend()
    T.interrupt(s, {kind='order', by=f.id, figure=f.id, mp=0, attack=true, allowed=brutalTargets(s, f, t)})
  elseif card=='noEscape' then
    strain(2); spend(); f.conditions.focused = true
    T.interrupt(s, {kind='order', by=f.id, figure=f.id, mp=0, attack=true, only=t.id})
  elseif card=='getCocky' then
    spend()
    if o.option=='strain' then f.strain = math.max(0, f.strain-2) else f.conditions.focused = true end
  elseif card=='suppressiveFire' then
    strain(1); spend()
    local ids = {}
    for id in pairs(p.hurt or {}) do ids[#ids+1] = id end
    table.sort(ids)
    for _,id in ipairs(ids) do
      local v = s.figures[id]
      if v and v.alive then
        p.prompts[#p.prompts+1] = {side=v.side, card=card, figure=id, options=v.conditions.stunned and {'damage'} or {'damage', 'stun'}}
      end
    end
  elseif card=='sustainedFire' then
    spend()
    T.interrupt(s, {kind='order', by=f.id, figure=f.id, mp=0, attack=true, stunAfter=true})
  elseif card=='surgicalStrike' then spend(); T.sufferStrain(s, tf, 1, card); T.harm(s, tf, 1, card)
  elseif card=='adrenalineRush' then
    spend()
    if T.test(s, tf.id, 'strength', 1, random) then tf.strain = math.max(0, tf.strain-3) end
  end
end

-- After an attack (in finishAttack): the cards that need no choice, and the moves offered as interrupts.
function T.cardsAfterAttack(s, p, f, t)
  local tf = (not t.object) and t or nil
  local dealt = p.dealt or 0
  if p.experimental and f.alive then T.harm(s, f, 1, 'experimentalArms') end
  if T.holds(f, 'execute') and isHero(f) and tf and not tf.alive then f.strain = math.max(0, f.strain-1) end
  if tf and tf.alive and T.holds(tf, 'defensiveStance') and dealt==0 then tf.conditions.focused = true end
  if T.holds(f, 'arcBlasters') and (p.weapon or f.unit.attack).type=='ranged' then
    local ids = {}
    for id in pairs(p.hurt or {}) do ids[#ids+1] = id end
    table.sort(ids)
    for _,id in ipairs(ids) do
      local v = s.figures[id]
      if v and v.alive and not T.test(s, id, 'strength', 1, currentOpts.random) then v.conditions.stunned = true end
    end
  end
  for _,id in ipairs(s.order) do
    local g = s.figures[id]
    if g.alive and T.hostile(g, f) and T.holds(g, 'jeswandiTraining') and T.cardReady(s, id, 'jeswandiTraining') and not g.conditions.focused then
      local d = T.distance(s, id, f.id)
      if d and d<=3 then g.conditions.focused = true; T.spendCard(s, id, 'jeswandiTraining') end
    end
  end
  if f.alive and T.holds(f, 'sidewinder') then T.interrupt(s, {kind='order', by=f.id, figure=f.id, mp=2, ability='sidewinder'}) end
  if tf and tf.alive and T.holds(tf, 'quickAsAWhip') then T.interrupt(s, {kind='order', by=tf.id, figure=tf.id, mp=1, ability='quickAsAWhip'}) end
  if p.stunAfter and f.alive then f.conditions.stunned = true end
  if p.decoy and tf and tf.alive then
    T.interrupt(s, {kind='place', by=tf.id, figure=tf.id, radius=3, focus=true, thenAttack=true, card='decoy'})
  end
end

-- Rampage: after Charge, each hostile figure next to Gaarkhan suffers 1 damage.
function T.rampage(s, f)
  if not (f.alive and T.holds(f, 'rampage')) then return end
  local near = {}
  for _,id in ipairs(s.order) do local o = s.figures[id]; if o.alive and T.hostile(o, f) and T.adjacent(s, f.id, id) then near[#near+1] = o end end
  for _,o in ipairs(near) do T.harm(s, o, 1, 'rampage') end
end

-- Disengage: a hostile figure enters a space within 3 of Mak; he may pay 1 strain for 3 movement points.
function T.disengageWatch(s, f)
  local out = {}
  for _,id in ipairs(s.order) do
    local g = s.figures[id]
    if g.alive and T.hostile(g, f) and T.holds(g, 'disengage') and T.cardReady(s, id, 'disengage') and strainRoom(g)>=1 then
      local d = T.distance(s, id, f.id)
      out[#out+1] = {id=id, near=d~=nil and d<=3}
    end
  end
  return out
end
function T.disengageCheck(s, f, watchers)
  for _,wt in ipairs(watchers or {}) do
    if not wt.near then
      local d = T.distance(s, wt.id, f.id)
      if d and d<=3 then T.interrupt(s, {kind='order', by=wt.id, figure=wt.id, mp=3, strainOnMove=1, card='disengage'}) end
    end
  end
end

-- Squares within n spaces of figure f, as spaces are counted.
local function squaresWithin(s, f, n)
  local prep = T.prepared(s).count
  local dist, queue, head = {}, {}, 1
  for _,sq in ipairs(T.squaresOf(f)) do local k = key(sq[1], sq[2]); dist[k] = 0; queue[#queue+1] = sq end
  while head<=#queue do
    local sq = queue[head]; head = head+1
    local k = key(sq[1], sq[2])
    if dist[k]<n then
      local row = prep[k]
      for i,d in ipairs(T.DIRECTIONS) do
        local nk = key(sq[1]+d[1], sq[2]+d[2])
        if row and row[i] and dist[nk]==nil then dist[nk] = dist[k]+1; queue[#queue+1] = {sq[1]+d[1], sq[2]+d[2]} end
      end
    end
  end
  local out = {}
  for k in pairs(dist) do out[#out+1] = k end
  table.sort(out)
  return out
end

-- Attacks a card opens: Target Acquired (figures do not block sight, +2 accuracy) and Trick Shot (sight traced from any
-- space within 3 spaces), each for 1 strain.
function T.attackVariants(s, f)
  local out = {}
  if T.holds(f, 'targetAcquired') and T.cardReady(s, f.id, 'targetAcquired') and strainRoom(f)>=1 then
    f.seeThrough = true
    local cs = T.attackChoices(s, f.id)
    f.seeThrough = nil
    for _,c in ipairs(cs) do out[#out+1] = {type='attack', target=c.target, space=c.space, with='target-acquired'} end
  end
  if T.holds(f, 'trickShot') and strainRoom(f)>=1 and f.unit.attack.type=='ranged' and f.w==1 and f.h==1 then
    local have, found, keys = {}, {}, {}
    for _,c in ipairs(T.attackChoices(s, f.id)) do have[c.target..'|'..tostring(c.space)] = true end
    local x0, y0 = f.x, f.y
    for _,k in ipairs(squaresWithin(s, f, 3)) do
      f.x, f.y = T.parsePos(k)
      for _,c in ipairs(T.attackChoices(s, f.id)) do
        local ck = c.target..'|'..tostring(c.space)
        if not have[ck] and not found[ck] then found[ck] = c; keys[#keys+1] = ck end
      end
    end
    f.x, f.y = x0, y0
    table.sort(keys)
    for _,ck in ipairs(keys) do local c = found[ck]; out[#out+1] = {type='attack', target=c.target, space=c.space, with='trick-shot'} end
  end
  return out
end

-- Who Command may choose: a friendly figure within 3 spaces, or with Air of Command any friendly figure in sight.
local function commandTargets(s, f)
  local out = {}
  for _,id in ipairs(s.order) do
    local o = s.figures[id]
    if o.alive and id~=f.id and o.side==f.side then
      local d = T.distance(s, f.id, id)
      if (d and d<=3) or (T.holds(f, 'airOfCommand') and T.sight(s, f.id, id)) then out[#out+1] = id end
    end
  end
  return out
end
T.commandTargets = commandTargets

-- The active figure's card uses in its activation.
function T.activationCards(s, a, f, mayMove, mayAttack)
  local out = {}
  local function add(o) out[#out+1] = o end
  local function ready(c) return T.holds(f, c) and T.cardReady(s, f.id, c) end
  local starting = a.actions==ACTIONS and a.mp==0 and a.strainMP==0 and next(a.did)==nil
  if ready('tacticalMovement') and starting then
    add({card='tacticalMovement', figure=f.id, target=f.id})
    for _,id in ipairs(s.order) do
      local g = s.figures[id]
      if g.alive and id~=f.id and g.side==f.side then local d = T.distance(s, f.id, id); if d and d<=3 then add({card='tacticalMovement', figure=f.id, target=id}) end end
    end
  end
  if ready('wookieeFortitude') and strainRoom(f)>=1 then
    if f.damage>0 then add({card='wookieeFortitude', figure=f.id, option='heal'}) end
    for _,c in ipairs({'bleeding', 'stunned', 'weakened'}) do if f.conditions[c] then add({card='wookieeFortitude', figure=f.id, option=c}) end end
  end
  if ready('rallyingShout') then
    for _,id in ipairs(s.order) do
      local g = s.figures[id]
      if g.alive and id~=f.id and isHero(g) and g.side==f.side and g.strain>0 and T.sight(s, f.id, id) then add({card='rallyingShout', figure=f.id, target=id}) end
    end
  end
  if ready('forceThrow') and strainRoom(f)>=2 then
    for _,id in ipairs(s.order) do
      local g = s.figures[id]
      if g.alive and id~=f.id and g.w==1 and g.h==1 then local d = T.distance(s, f.id, id); if d and d<=3 then add({card='forceThrow', figure=f.id, target=id}) end end
    end
  end
  if ready('supplyNetwork') then add({card='supplyNetwork', figure=f.id, option='peek'}) end
  if ready('expertise') and a.did.interacted and strainRoom(f)>=1 then add({card='expertise', figure=f.id}) end
  if ready('masterstroke') and a.did['special:command'] then
    for _,id in ipairs(commandTargets(s, f)) do add({card='masterstroke', figure=f.id, target=id}) end
  end
  -- Card special actions: each costs an action (and only one each an activation).
  if a.actions>=1 then
    local function special(c) return T.holds(f, c) and not a.did['card:'..c] end
    if special('superiorPositioning') and strainRoom(f)>=1 and mayMove then
      add({card='superiorPositioning', figure=f.id})
      for _,d in ipairs(T.reachList(s, f.id, stat(f, 'speed'))) do add({card='superiorPositioning', figure=f.id, to=d.key}) end
    end
    if special('dancingWeapon') and strainRoom(f)>=1 and mayAttack and f.unit.attack.type=='melee' then add({card='dancingWeapon', figure=f.id}) end
    if special('wayOfTheSarlacc') and strainRoom(f)>=2 and mayAttack and f.unit.attack.type=='melee' then
      local any = false
      for _,id in ipairs(s.order) do local o = s.figures[id]; if o.alive and T.hostile(o, f) and T.adjacent(s, f.id, id) then any = true end end
      if any then add({card='wayOfTheSarlacc', figure=f.id}) end
    end
    if special('hammerAndAnvil') and strainRoom(f)>=2 and mayAttack then
      for _,gid in ipairs(s.order) do
        local g = s.figures[gid]
        if g.alive and gid~=f.id and g.side==f.side then
          for _,tid in ipairs(T.targets(s, f.id)) do
            if s.figures[tid] and mayAttackNow(s, g, tid) then add({card='hammerAndAnvil', figure=f.id, target=gid, target2=tid}) end
          end
        end
      end
    end
    if T.holds(f, 'supplyNetwork') and not (s.depleted and s.depleted[f.id..':supplyNetworkDraw']) then add({card='supplyNetwork', figure=f.id, option='draw'}) end
    if T.holds(f, 'riotGrenades') and T.cardReady(s, 'imperial', 'riotGrenades') then
      for _,k in ipairs(squaresWithin(s, f, 3)) do add({card='riotGrenades', figure=f.id, to=k}) end
    end
    if f.side=='imperial' and imperialHas(s, 'technicalSupport') and hasTrait(f, 'droid') and not a.did['card:technicalSupport'] then
      for _,id in ipairs(s.order) do
        local g = s.figures[id]
        if g.alive and id~=f.id and g.side==f.side and T.adjacent(s, f.id, id) then
          if next(g.conditions) then add({card='technicalSupport', figure=f.id, target=id, option='discard'}) end
          if not g.conditions.focused then add({card='technicalSupport', figure=f.id, target=id, option='focus'}) end
          if g.damage>0 then add({card='technicalSupport', figure=f.id, target=id, option='heal'}) end
        end
      end
    end
  end
  return out
end

local function activationCardEffect(s, o, random)
  local a = s.active
  local f = s.figures[a.figure]
  local card = o.card
  local function spend(owner) T.spendCard(s, owner or f.id, card) end
  local function strain(n) T.sufferStrain(s, f, n, card) end
  local function action() a.actions = a.actions-1; a.did['card:'..card] = true end
  if card=='tacticalMovement' then
    spend()
    if o.target==f.id then a.mp = a.mp+2 else T.interrupt(s, {kind='order', by=o.target, figure=o.target, mp=2}) end
  elseif card=='wookieeFortitude' then
    strain(1); spend()
    if o.option=='heal' then f.damage = math.max(0, f.damage-2) else f.conditions[o.option] = nil end
  elseif card=='rallyingShout' then
    spend(); local g = s.figures[o.target]; g.strain = math.max(0, g.strain-2)
  elseif card=='forceThrow' then
    strain(2); spend()
    local g = s.figures[o.target]
    if T.test(s, f.id, 'insight', 1, random) then
      local hurt = T.hostile(g, f) and 1 or nil
      if #T.pushSquares(s, g, 3)>0 then s.pending = {kind='push', by=f.id, figure=g.id, spaces=3, hurtAfter=hurt, card=card}
      elseif hurt then T.harm(s, g, 1, card) end
    end
  elseif card=='supplyNetwork' then
    if o.option=='peek' then
      spend()
      log(s, {event='supplyPeek', figure=f.id, passed=T.test(s, f.id, 'insight', 1, random)})
    else
      action(); s.depleted = s.depleted or {}; s.depleted[f.id..':supplyNetworkDraw'] = true
      log(s, {event='supplyDraw', figure=f.id})
      afterAction(s, f)
    end
  elseif card=='expertise' then strain(1); spend(); a.actions = a.actions+1
  elseif card=='masterstroke' then
    spend()
    local m = s.figures[o.target]
    s.pending = {kind='order', by=f.id, figure=o.target, mp=s.mode=='skirmish' and 2 or stat(m, 'speed'), attack=true}
  elseif card=='superiorPositioning' then
    action(); strain(1); log(s, {event='card', card=card, owner=f.id})
    if o.to then moveTo(s, f, T.reach(s, f.id, stat(f, 'speed'))[o.to], card) end
    f.conditions.focused = true
    afterAction(s, f)
  elseif card=='dancingWeapon' then
    action(); strain(1); log(s, {event='card', card=card, owner=f.id})
    local base = f.unit.attack
    local dice, surges = {}, {}
    for i,c in ipairs(base.dice) do dice[i] = c end
    dice[#dice+1] = 'blue'
    for i,sg in ipairs(base.surges or {}) do surges[i] = sg end
    surges[#surges+1] = {cost=1, accuracy=2, damage=1, ability='dancingWeapon'}
    s.pending = {kind='followAttack', by=f.id, figure=f.id, weapon={type='ranged', dice=dice, surges=surges, traits=base.traits}}
  elseif card=='wayOfTheSarlacc' then
    action(); strain(2); log(s, {event='card', card=card, owner=f.id})
    local allowed, n = {}, 0
    for _,id in ipairs(s.order) do local g = s.figures[id]; if g.alive and T.hostile(g, f) and T.adjacent(s, f.id, id) then allowed[id] = true; n = n+1 end end
    s.pending = {kind='followAttack', by=f.id, figure=f.id, left=n, allowed=allowed, melee=true}
  elseif card=='hammerAndAnvil' then
    action(); strain(2); log(s, {event='card', card=card, owner=f.id})
    local enemy = s.figures[o.target2]
    s.pending = {kind='window', window='hammer', sides={}, index=1, figure=f.id, friend=o.target, enemy=o.target2, done={},
      prompts={{side=enemy.side, card=card, options={'commander-first', 'friend-first'}}}}
  elseif card=='riotGrenades' then
    action(); T.spendCard(s, 'imperial', card)
    local cx, cy = T.parsePos(o.to)
    local hit = {}
    for _,id in ipairs(s.order) do
      local g = s.figures[id]
      if g.alive then
        for _,sq in ipairs(T.squaresOf(g)) do if math.abs(sq[1]-cx)<=1 and math.abs(sq[2]-cy)<=1 then hit[#hit+1] = id break end end
      end
    end
    for _,id in ipairs(hit) do
      if not T.test(s, id, 'insight', 1, random) then T.sufferStrain(s, s.figures[id], 1, card) end
    end
    afterAction(s, f)
  elseif card=='technicalSupport' then
    action(); log(s, {event='card', card=card, owner='imperial'})
    local g = s.figures[o.target]
    if o.option=='discard' then g.conditions = {} elseif o.option=='focus' then g.conditions.focused = true else g.damage = math.max(0, g.damage-3) end
    afterAction(s, f)
  end
end

-- Windows outside attacks: the end of a round (Weary Target, which the Empire must use if a hero qualifies, Hidden
-- Detonators, Shock and Awe's extra token), the end of an Imperial Trooper's activation (Combat Medic), and after a hero
-- rests (Battle Meditation, Exploit Weakness).
function T.windowCards(s, p)
  local out, mandatory = {}, false
  local side = p.sides[p.index]
  local function add(o) out[#out+1] = o end
  p.done = p.done or {}
  if p.window=='endOfRound' and side=='imperial' then
    if imperialHas(s, 'wearyTarget') and not p.done.wearyTarget then
      for _,id in ipairs(s.order) do
        local g = s.figures[id]
        if g.alive and isHero(g) and g.strain<stat(g, 'endurance') then add({card='wearyTarget', target=id}); mandatory = true end
      end
    end
    if imperialHas(s, 'hiddenDetonators') and T.cardReady(s, 'imperial', 'hiddenDetonators') and (s.threat or 0)>=1 then
      for _,id in ipairs(s.order) do local g = s.figures[id]; if g.alive and g.side=='imperial' then add({card='hiddenDetonators', target=id}) end end
    end
    if imperialHas(s, 'shockAndAwe') and not p.done.shockAndAwe and (s.threat or 0)>=1 then add({card='shockAndAwe', option='token'}) end
  elseif p.window=='endOfRound' and side=='rebel' and not p.done.heroic then
    -- Heroic: the hero holding the second activation token gives it to another hero, if it can (Heroic; Activation).
    local holder = nil
    for _,gid in ipairs(s.groupOrder) do
      local g = s.groups[gid]
      local f = s.figures[g.figures[1]]
      if g.side=='rebel' and g.activations>=2 and f and isHero(f) and T.holds(f, 'heroic') then holder = gid end
    end
    if holder then
      for _,gid in ipairs(s.groupOrder) do
        local g = s.groups[gid]
        local f = s.figures[g.figures[1]]
        if gid~=holder and g.side=='rebel' and g.activations<2 and f and f.alive and isHero(f) and T.holds(f, 'heroic') then
          add({card='heroic', figure=s.figures[s.groups[holder].figures[1]].id, target=f.id}); mandatory = true
        end
      end
    end
  elseif p.window=='endActivation' and side=='imperial' then
    local f = s.figures[p.figure]
    if f and f.alive and f.side=='imperial' and hasTrait(f, 'trooper') and imperialHas(s, 'combatMedic') and T.cardReady(s, 'imperial', 'combatMedic') and (s.threat or 0)>=1 then
      add({card='combatMedic', target=f.id})
    end
  elseif p.window=='rest' then
    local f = s.figures[p.figure]
    if side==f.side and T.holds(f, 'battleMeditation') and not p.done.battleMeditation then
      for _,id in ipairs(s.order) do local g = s.figures[id]; if g.alive and g.side==f.side then add({card='battleMeditation', target=id}) end end
    end
    if side=='imperial' and isHero(f) and imperialHas(s, 'exploitWeakness') and T.cardReady(s, 'imperial', 'exploitWeakness') then
      for _,id in ipairs(s.order) do local g = s.figures[id]; if g.alive and g.side=='imperial' and not g.conditions.stunned then add({card='exploitWeakness', target=id}) end end
    end
  end
  return out, mandatory
end

local function windowAdvance(s, p)
  if p.prompts and #p.prompts>0 then return end
  while p.index<=#p.sides do
    if #(T.windowCards(s, p))>0 then return end
    p.index = p.index+1
  end
  s.pending = nil
  if p.window=='endOfRound' then T.endOfRoundAbilities(s)
  elseif p.window=='endActivation' then endFigureFinish(s)
  elseif p.window=='rest' then afterAction(s, s.figures[p.figure])
  elseif p.window=='hammer' then
    local first, second = p.figure, p.friend
    if p.first=='friend-first' then first, second = p.friend, p.figure end
    T.interrupt(s, {kind='order', by=first, figure=first, mp=0, attack=true, only=p.enemy})
    T.interrupt(s, {kind='order', by=second, figure=second, mp=0, attack=true, only=p.enemy, noDefence=true})
    afterAction(s, s.figures[p.figure])
  end
end

function T.openWindow(s, name, spec)
  if name=='endOfRound' and imperialHas(s, 'shockAndAwe') then
    s.cardTokens = s.cardTokens or {}
    s.cardTokens.shockAndAwe = (s.cardTokens.shockAndAwe or 0)+1
  end
  local p = {kind='window', window=name, sides=spec.sides, index=1, figure=spec.figure, prompts={}, done={}}
  local prev = s.pending
  s.pending = p
  while p.index<=#p.sides do
    if #(T.windowCards(s, p))>0 then return true end
    p.index = p.index+1
  end
  s.pending = prev
  return false
end

local function windowCardEffect(s, p, o, random)
  local card = o.card
  if card=='wearyTarget' then p.done.wearyTarget = true; log(s, {event='card', card=card, owner='imperial'}); T.sufferStrain(s, s.figures[o.target], 2, card)
  elseif card=='hiddenDetonators' then
    s.threat = s.threat-1; T.spendCard(s, 'imperial', card)
    local g = s.figures[o.target]
    local near = {}
    for _,id in ipairs(s.order) do local x = s.figures[id]; if x.alive and id~=g.id and T.adjacent(s, id, g.id) then near[#near+1] = x end end
    for _,oid in ipairs(s.objectOrder) do local x = s.objects[oid]; if x.alive and T.adjacent(s, oid, g.id) then near[#near+1] = x end end
    for _,x in ipairs(near) do T.harm(s, x, 2, card) end
    if g.alive then T.harm(s, g, stat(g, 'health')-g.damage, card) end
  elseif card=='shockAndAwe' then
    p.done.shockAndAwe = true; s.threat = s.threat-1; s.cardTokens.shockAndAwe = s.cardTokens.shockAndAwe+1
    log(s, {event='card', card=card, owner='imperial'})
  elseif card=='heroic' then
    p.done.heroic = true
    s.groups[s.figures[o.figure].group].activations = 1
    s.groups[s.figures[o.target].group].activations = 2
    log(s, {event='heroicToken', from=o.figure, to=o.target})
  elseif card=='combatMedic' then
    s.threat = s.threat-1; T.spendCard(s, 'imperial', card)
    local f = s.figures[o.target]
    for _,id in ipairs(s.order) do
      local g = s.figures[id]
      if g.alive and g.side=='imperial' and (id==f.id or T.adjacent(s, id, f.id)) then g.damage = math.max(0, g.damage-2) end
    end
  elseif card=='battleMeditation' then
    p.done.battleMeditation = true; log(s, {event='card', card=card, owner=p.figure})
    if T.test(s, p.figure, 'insight', 1, random) then s.figures[o.target].conditions.focused = true end
  elseif card=='exploitWeakness' then
    T.spendCard(s, 'imperial', card)
    local g = s.figures[o.target]
    T.interrupt(s, {kind='order', by=g.id, figure=g.id, mp=stat(g, 'speed'), attack=true, only=p.figure})
  end
end

function T.applyCard(s, o, random)
  local p = s.pending
  if p and p.kind=='attack' then
    if not o.card then p.windowIndex = p.windowIndex+1; continueAttack(s); return end
    attackCardEffect(s, p, o, random)
    if s.pending==p then continueAttack(s) end
    return
  end
  if p and p.kind=='window' then
    if not o.card then p.index = p.index+1
    else windowCardEffect(s, p, o, random) end
    windowAdvance(s, p)
    return
  end
  activationCardEffect(s, o, random)
end

function T.applyChoice(s, o, random)
  local p = s.pending
  local pr = table.remove(p.prompts, 1)
  if pr.card=='preyUponDoubt' then
    if o.option=='strain' then T.sufferStrain(s, s.figures[pr.figure], 1, pr.card) else p.boost.evade = p.boost.evade+1 end
  elseif pr.card=='suppressiveFire' then
    local v = s.figures[pr.figure]
    if o.option=='stun' then v.conditions.stunned = true else T.harm(s, v, 1, pr.card) end
  elseif pr.card=='hammerAndAnvil' then
    p.first = o.option
  end
  if p.kind=='attack' then continueAttack(s) else windowAdvance(s, p) end
end

-- Mission rules the runner sets ---------------------------------------------------------------------------------------
-- Incapacitated figures (Rules Reference, Incapacitated; a mission's incapacitate rule, {id, who, actions, only}): who is
-- 'hero' or 'heroes' (a hero who would withdraw) or a list of figure ids (a figure that would be defeated); actions is
-- how many actions it has when it activates (a number, or a list such as {'move'}, whose length counts and whose one
-- entry is the only action it may take); only='move' likewise. An incapacitated figure stays on the map under its
-- player, discards its conditions and takes no more, cannot suffer damage or be targeted, does not block sight or cost
-- more to move through, and no figure ends a move in its space (a Massive one may still push it). The mission ends it
-- with T.endIncapacitation.
function T.addIncapacitation(s, rule)
  T.removeIncapacitation(s, rule.id)
  s.incapacitation[#s.incapacitation+1] = rule
end
function T.removeIncapacitation(s, id)
  s.incapacitation = s.incapacitation or {}
  for i=#s.incapacitation,1,-1 do if id~=nil and s.incapacitation[i].id==id then table.remove(s.incapacitation, i) end end
end
function T.incapacitationFor(s, f)
  for _,r in ipairs(s.incapacitation or {}) do
    local w = r.who
    if (w=='hero' or w=='heroes') and isHero(f) then return r end
    if w==f.id then return r end
    if type(w)=='table' then for _,id in ipairs(w) do if id==f.id then return r end end end
  end
  return nil
end
function T.incapacitate(s, id, rule)
  local f = s.figures[id]
  rule = rule or T.incapacitationFor(s, f) or {actions=1}
  local n = type(rule.actions)=='table' and #rule.actions or rule.actions or 1
  local only = rule.only or (type(rule.actions)=='table' and #rule.actions==1 and rule.actions[1]) or nil
  f.incapacitated = {actions=n, only=only, rule=rule.id}
  f.conditions = {}
  f.damage = stat(f, 'health')
  log(s, {event='incapacitated', figure=id, rule=rule.id})
end
function T.endIncapacitation(s, id)
  local f = s.figures[id]
  if not f.incapacitated then return end
  f.incapacitated = nil
  f.damage = math.min(f.damage, stat(f, 'health')-1)
  log(s, {event='incapacitationEnded', figure=id})
end

-- Figures that act after others (a mission's actsAfter rule, {id, figure, after, actions}): the figure (a unit id, group id
-- or figure id) does not activate as usual; after each hero's activation (after='hero'), or each Imperial group's
-- (after='imperial-group'), it takes actions (1 if not given) as an extra activation of its own, then play goes on as it
-- would have. Its group is never ready, so the round ends without it.
function T.addActsAfter(s, rule)
  T.removeActsAfter(s, rule.id)
  s.actsAfter[#s.actsAfter+1] = rule
end
function T.removeActsAfter(s, id)
  s.actsAfter = s.actsAfter or {}
  for i=#s.actsAfter,1,-1 do if id~=nil and s.actsAfter[i].id==id then table.remove(s.actsAfter, i) end end
end
local function ruleNames(r, g, f) return f and (f.unit.id==r.figure or f.id==r.figure or g.id==r.figure) end
function T.actsAfterRule(s, g)
  for _,r in ipairs(s.actsAfter or {}) do
    for _,id in ipairs(g.figures) do if ruleNames(r, g, s.figures[id]) then return r end end
  end
  return nil
end
-- What acts after group g's activation: {{group, figure, actions, rule}, ...}.
function T.actsAfterQueue(s, g)
  local out = {}
  if not g or T.actsAfterRule(s, g) then return out end
  local first = s.figures[g.figures[1]]
  for _,r in ipairs(s.actsAfter or {}) do
    local fits = (r.after=='hero' and first and isHero(first)) or (r.after=='imperial-group' and g.side=='imperial')
    if fits then
      for _,gid in ipairs(s.groupOrder) do
        local og = s.groups[gid]
        for _,id in ipairs(og.figures) do
          local f = s.figures[id]
          if f.alive and ruleNames(r, og, f) then out[#out+1] = {group=gid, figure=id, actions=r.actions or 1, rule=r.id} end
        end
      end
    end
  end
  return out
end

-- Tests a mission lets a figure make by interacting (a mission's interact rule with a test, {id, target, by, attributes,
-- successes, byColour={colour={attributes, successes}}, opens}): target is a door or token id; by is 'rebel', 'imperial',
-- 'hero', 'any' or a list of figure ids. Each attribute the figure may test is an interact choice with option=attribute,
-- offered beside a door (closed, even if locked to it) or next to a token. A failed test leaves its successes on the
-- target for the next try (Attribute Tests). A pass opens the door tested, or the door the rule opens; the test is logged
-- ('test', with rule and subject) for the mission to act on.
function T.addTest(s, rule)
  T.removeTest(s, rule.id)
  s.tests[#s.tests+1] = rule
end
function T.removeTest(s, id)
  s.tests = s.tests or {}
  for i=#s.tests,1,-1 do if id~=nil and s.tests[i].id==id then table.remove(s.tests, i) end end
end
local function testerFits(r, f)
  local by = r.by or 'any'
  if by=='any' then return true end
  if by=='hero' or by=='heroes' then return isHero(f) end
  if by=='rebel' or by=='imperial' then return f.side==by end
  if by==f.id then return true end
  if type(by)=='table' then for _,id in ipairs(by) do if id==f.id then return true end end end
  return false
end
local function testSpec(s, r, target)
  if r.byColour then
    local tok = s.tokens[target]
    return tok and r.byColour[tok.colour] or nil
  end
  return r
end
-- A door or token whose s.allow entry is {test={attributes, successes}, by=} works as a test rule for it.
local function allowTests(s)
  local out = {}
  for _,r in ipairs(s.tests or {}) do out[#out+1] = r end
  local ids = {}
  for id,v in pairs(s.allow or {}) do if type(v)=='table' and v.test then ids[#ids+1] = id end end
  table.sort(ids)
  for _,id in ipairs(ids) do
    local v = s.allow[id]
    out[#out+1] = {id='allow:'..id, target=id, by=v.by or v.test.by or 'any', attributes=v.test.attributes, successes=v.test.successes, opens=v.test.opens}
  end
  return out
end
function T.testFor(s, f, target)
  for _,r in ipairs(allowTests(s)) do
    if r.target==target and testerFits(r, f) and testSpec(s, r, target) then return r end
  end
  return nil
end
function T.testChoices(s, f)
  local out = {}
  for _,r in ipairs(allowTests(s)) do
    local id = r.target
    local ok = false
    local door = s.map.doors[id]
    if door and s.doors[id] and not s.doors[id].open then
      for _,sq in ipairs(T.squaresOf(f)) do if door.squares[key(sq[1], sq[2])] then ok = true end end
    elseif s.tokens[id] and s.tokens[id].active then
      local tok = s.tokens[id]
      for _,sq in ipairs(T.squaresOf(f)) do if math.abs(sq[1]-tok.x)<=1 and math.abs(sq[2]-tok.y)<=1 then ok = true end end
    end
    local spec = ok and testerFits(r, f) and not ability(f, 'non-sentient') and testSpec(s, r, id)
    if spec then
      for _,attr in ipairs(spec.attributes or {}) do
        out[#out+1] = {type='interact', target=id, option=attr}
      end
    end
  end
  return out
end
function T.applyTest(s, f, o, random)
  local r = T.testFor(s, f, o.target)
  local spec = testSpec(s, r, o.target)
  local passed = T.test(s, f.id, o.option, spec.successes or 1, random, o.target)
  local entry = s.log[#s.log]
  if entry and entry.event=='test' then entry.rule = r.id end
  if passed then
    local door = s.doors[o.target] and o.target or r.opens
    if type(door)=='table' then door = door[o.target] end
    if door and s.doors[door] and not s.doors[door].open then
      s.doors[door].open = true
      log(s, {event='doorOpened', door=door, figure=f.id, cause='test', rule=r.id})
    end
  end
end

-- Doors as the mission changes them: open one, open every door, close one (locked to everyone, or as given).
function T.openDoor(s, id, cause)
  if s.doors[id] and not s.doors[id].open then
    s.doors[id].open = true
    log(s, {event='doorOpened', door=id, cause=cause or 'mission'})
  end
end
function T.openAllDoors(s, cause)
  local ids = {}
  for id in pairs(s.doors) do ids[#ids+1] = id end
  table.sort(ids)
  for _,id in ipairs(ids) do T.openDoor(s, id, cause) end
end
function T.closeDoor(s, id, locked)
  if not s.doors[id] then return end
  s.doors[id].open = false
  if locked~=nil then s.allow[id] = locked==true and false or locked end
  log(s, {event='doorClosed', door=id})
end

-- The names the shared mission runner calls (13 November 2026).
T.actsAfter = T.addActsAfter
T.openWithTest = T.addTest

-- A figure or group changes side (a neutral captive freed, a saboteur joining): its group and every figure in it.
function T.setSide(s, id, side)
  local gid = s.groups[id] and id or (s.figures[id] and s.figures[id].group)
  local g = s.groups[gid]
  assert(g, 'no figure or group '..tostring(id))
  g.side = side
  for _,fid in ipairs(g.figures) do s.figures[fid].side = side end
  log(s, {event='sideChanged', group=gid, side=side})
end

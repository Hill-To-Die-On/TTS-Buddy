-- Imperial Assault: one play of a mission, with Buddy as games master. Pure Lua with no Tabletop Simulator calls,
-- Lua 5.2 compatible. It joins the three layers: the tactics state (IATactics), the mission tracker (IAMission) and
-- the mission's own rules and effects, which the games master carries out.
--
-- IAPlay.new{mission=, heroes={{unit='fenn', seat='Blue'}, ...}, random=} sets the mission up: the grid, the heroes
-- at the entrance, the initial Imperial groups on their squares, the mission's rules (attackable objects, doors
-- locked to one side) and the tracker.
-- IAPlay.legal(p) lists every choice open now: the tactics' own (less any the mission forbids), the mission's own
-- actions (attacking an object), and the mission's decisions (a choice of response, a deployment point, the status
-- phase's reinforcements). IAPlay.chooser(p) says which side chooses, IAPlay.chooserSeat(p) which seat.
-- IAPlay.act(p, choice) applies one; it returns true and the news (lines to announce, in our own words), or false and
-- why. Facts go to the tracker after every choice: a door opening, the end of a round, every hero wounded, an object
-- destroyed. What fires is carried out at once; an ending sets p.over and p.result, which the campaign reads.
--
-- Simplified, for now (each marked in the code):
--   - attacks on objects spend surges by themselves: accuracy first when short, then damage and pierce;
--   - the status phase's reinforcing comes after the tactics' end-of-round abilities, not before them;
--   - a deploy into an area goes to the free square nearest the area's first square.
IAPlay = IAPlay or {}
local P = IAPlay
local T = IATactics

local function parse(at)
  local x, y = string.match(tostring(at or ''), '^(%d+),(%d+)$')
  return tonumber(x), tonumber(y)
end
local function key(x, y) return x..','..y end
local function names(list)
  if #list<=1 then return list[1] or '' end
  return table.concat(list, ', ', 1, #list-1)..' and '..list[#list]
end
P.names = names

-- Names ------------------------------------------------------------------------------------------------------------
function P.figureName(p, fid)
  local s = p.s
  local f = s.figures[fid]
  if not f then return tostring(fid) end
  local g = s.groups[f.group]
  local n = f.unit.name or fid
  if #g.figures>1 then
    for i,id in ipairs(g.figures) do if id==fid then n = n..' '..i end end
  end
  return n
end
local function objectName(p, id)
  local o = p.objects[id]
  if not o then return id end
  if o.kind=='door' then
    local mo = nil
    for _,m in ipairs(p.mission.map.objects) do if m.id==id then mo = m end end
    local leads = mo and mo.leadsTo
    return leads and ('the '..string.gsub(leads, '^%l', string.upper)..' door') or 'the door'
  end
  return 'the '..string.gsub(id, '%-', ' ')
end
P.objectName = objectName
local function pointName(id) return 'the '..string.gsub(id, '%-', ' ')..' point' end
local function squareName(posKey)
  local x, y = T.parsePos(posKey)
  return key(x, y)
end
P.squareName = squareName

-- Setting up -------------------------------------------------------------------------------------------------------
local function deployReady(s, spec)
  local g, why = T.deploy(s, spec)
  assert(g, why)
  return g
end

function P.new(o)
  local m = assert(o.mission, 'which mission?')
  local grid = assert(IAMap.maps[m.map.grid], 'no grid called '..tostring(m.map.grid))
  local setup = m.setup
  assert(type(o.heroes)=='table' and #o.heroes>=1, 'a mission needs heroes')
  local groups = {}
  for _,unit in ipairs(setup.initial) do
    local u = assert(T.UNITS[unit], 'unknown unit '..unit)
    local at = setup.positions and setup.positions[unit]
    if at then
      local figures = {}
      for i=1,(u.figures or 1) do
        local x, y = parse(at[i])
        figures[i] = {id=unit..'-'..i, at={x, y}}
      end
      groups[#groups+1] = {id=unit, side='imperial', unit=unit, figures=figures}
    end
  end
  local s = T.new{map=grid, mode='campaign', threat=setup.threat, threatLevel=setup.threatLevel, round=setup.round, groups=groups}
  local p = {mission=m, s=s, random=o.random or math.random, objects={}, objectOrder={}, points={}, lockedFor={imperial={}, rebel={}},
    tracker=IAMission.new(m), decisions={}, seatOf={}, heroes={}, reserved={}, news={}, fired={}, facts={}, result=nil, over=nil,
    rewards={}, crates=0, lastRoll=nil, round=s.round}
  -- Initial groups the map doesn't place go to the green point.
  for _,unit in ipairs(setup.initial) do
    if not (setup.positions and setup.positions[unit]) then deployReady(s, {id=unit, unit=unit, side='imperial', point='green'}) end
  end
  for i,unit in ipairs(setup.reserved or {}) do p.reserved[#p.reserved+1] = {unit=unit, id=unit..'-reserve-'..i} end
  -- Heroes, on the free squares nearest the entrance. With two heroes each activates twice a round.
  local ex, ey = nil, nil
  for _,pt in ipairs(grid.points) do if pt.kind=='entrance' then ex, ey = parse(pt.at) end end
  assert(ex, 'the grid has no entrance')
  for _,h in ipairs(o.heroes) do
    local u = assert(T.UNITS[h.unit], 'unknown hero '..tostring(h.unit))
    assert(u.hero, h.unit..' is not a hero')
    deployReady(s, {id=h.unit, unit=h.unit, side='rebel', at={ex, ey}, figures={h.unit}, activations=#o.heroes==2 and 2 or 1})
    p.seatOf[h.unit] = h.seat
    p.heroes[#p.heroes+1] = {unit=h.unit, seat=h.seat}
  end
  s.turn = 'rebel'
  for _,mo in ipairs(m.map.objects or {}) do
    local x, y = parse(mo.at)
    p.objects[mo.id] = {id=mo.id, kind=mo.kind, x=x, y=y, damage=0, destroyed=false}
    p.objectOrder[#p.objectOrder+1] = mo.id
  end
  for _,pt in ipairs(m.map.points or {}) do p.points[pt.id] = {id=pt.id, kind=pt.kind, colour=pt.colour, active=pt.active~=false, at=pt.at} end
  for _,r in ipairs(m.rules or {}) do
    if r.target then
      for _,id in ipairs(p.objectOrder) do
        local ob = p.objects[id]
        if ob.kind==r.target then ob.attackable = {by=r.by, health=r.health, defence=r.defence, fixed=r.block or 0, block=r.blockNextToImperial or 0} end
      end
    end
    if r.allow and r.side then
      for id,v in pairs(r.allow) do if v==false then p.lockedFor[r.side][id] = true end end
    end
  end
  local err = T.check(s)
  assert(err==nil, err)
  p.seen = #s.log
  return p
end

-- Seats and sides ---------------------------------------------------------------------------------------------------
function P.chooser(p)
  if p.over then return nil end
  if p.decisions[1] then return p.decisions[1].by end
  if p.s.stalled then return nil end
  return T.chooser(p.s)
end

-- The figure a choice now concerns, if one: the defender for its rerolls, the attacker otherwise, the ordered or
-- activating figure.
local function figureOfConcern(p)
  local s = p.s
  local pend = s.pending
  if pend then
    if pend.kind=='attack' then return pend.stage=='defenceRerolls' and pend.target or pend.attacker end
    return pend.by or pend.figure
  end
  if s.active and s.active.figure then return s.active.figure end
  if s.active then return s.active.remaining[1] end
end
P.figureOfConcern = figureOfConcern

-- The seat whose choice it is now: Black for the Empire; for the Rebels, the seat of the hero concerned, or nil when
-- any Rebel seat with a ready hero may choose which hero activates.
function P.chooserSeat(p, imperialSeat)
  local side = P.chooser(p)
  if side=='imperial' then return imperialSeat or 'Black' end
  if side~='rebel' then return nil end
  local fid = figureOfConcern(p)
  return fid and p.seatOf[fid] or nil
end

-- Rebel seats with a hero ready to activate now.
function P.readySeats(p)
  local out, seen = {}, {}
  if P.chooser(p)~='rebel' or p.s.active or p.s.pending or p.decisions[1] then return out end
  for _,gid in ipairs(T.readyGroups(p.s, 'rebel')) do
    local seat = p.seatOf[gid]
    if seat and not seen[seat] then seen[seat] = true; out[#out+1] = seat end
  end
  return out
end

-- Attacking objects (the mission's rule, not yet in the tactics) ------------------------------------------------------
-- A stand-in figure on the object's square, so the tactics' own sight, adjacency and counting can be asked about it.
local GHOST = '~object'
local function withGhost(s, x, y, side, fn)
  s.figures[GHOST] = {id=GHOST, group=GHOST, side=side, unit={name='object', defence={}}, x=x, y=y, w=1, h=1, damage=0, strain=0,
    conditions={}, alive=true}
  s.order[#s.order+1] = GHOST
  local ok, a, b = pcall(fn)
  s.figures[GHOST] = nil
  table.remove(s.order)
  if not ok then error(a, 0) end
  return a, b
end
-- The squares an object can be targeted on: its own, or a door's squares.
local function objectSquares(p, ob)
  if ob.kind=='door' then
    local out = {}
    local d = p.s.map.doors[ob.id]
    for k in pairs(d and d.squares or {}) do local x, y = parse(k); out[#out+1] = {x, y} end
    table.sort(out, function(a, b) if a[2]~=b[2] then return a[2]<b[2] end return a[1]<b[1] end)
    return out
  end
  return {{ob.x, ob.y}}
end
-- How figure f could attack object ob now: the square and the distance, or nil.
local function aimAt(p, f, ob)
  local s = p.s
  local w = f.unit.attack
  if not w then return nil end
  for _,sq in ipairs(objectSquares(p, ob)) do
    local ok, d = withGhost(s, sq[1], sq[2], T.opposite(f.side), function()
      local near = T.adjacent(s, f.id, GHOST)
      local dist = T.distance(s, f.id, GHOST)
      local hit = nil
      if w.type=='melee' then
        hit = near or (w.reach and dist~=nil and dist<=2 and T.sight(s, f.id, GHOST))
      else
        hit = T.sight(s, f.id, GHOST)
        if hit and w.awkward and near then hit = false end
      end
      return hit, dist
    end)
    if ok then return {x=sq[1], y=sq[2], distance=d or 0} end
  end
  return nil
end
local function mayAttackNow(s, f, a)
  if f.conditions.stunned then return false end
  if a.did.attack and not T.attacksAgain(f) then return false end
  for _,ab in ipairs(f.unit.abilities or {}) do if ab.id=='tripod' and a.did.moved then return false end end
  return true
end

-- Legal choices ---------------------------------------------------------------------------------------------------
local function keep(p, c)
  if c.type~='interact' then return true end
  local s = p.s
  local side = T.chooser(s)
  if s.doors[c.target] then return not p.lockedFor[side][c.target] end
  local ob = p.objects[c.target]
  local t = s.tokens[c.target]
  -- A terminal the mission makes a target is attacked, not used.
  if t and t.kind=='terminal' and ob and ob.attackable then return false end
  return true
end

function P.legal(p)
  local out = {}
  if p.over then return out end
  local d = p.decisions[1]
  if d then
    for i,o in ipairs(d.options) do out[#out+1] = {type='decide', option=i, label=o.label, key='decide|'..i} end
    return out
  end
  local s = p.s
  for _,c in ipairs(T.legal(s)) do if keep(p, c) then out[#out+1] = c end end
  local a = s.active
  if a and a.figure and not s.pending and a.actions>0 then
    local f = s.figures[a.figure]
    if mayAttackNow(s, f, a) then
      for _,id in ipairs(p.objectOrder) do
        local ob = p.objects[id]
        if ob.attackable and not ob.destroyed and ob.attackable.by==f.side and aimAt(p, f, ob) then
          out[#out+1] = {type='attackObject', target=id, key='attackObject|'..id}
        end
      end
    end
  end
  return out
end

-- Describing choices and what happened ----------------------------------------------------------------------------
local function surgeText(ab)
  local parts = {}
  if ab.damage then parts[#parts+1] = '+'..ab.damage..' damage' end
  if ab.accuracy then parts[#parts+1] = '+'..ab.accuracy..' accuracy' end
  if ab.pierce then parts[#parts+1] = 'pierce '..ab.pierce end
  if ab.recover then parts[#parts+1] = 'recover '..ab.recover..' strain' end
  if ab.heal then parts[#parts+1] = 'recover '..ab.heal..' damage' end
  if ab.blast then parts[#parts+1] = 'blast '..ab.blast end
  if ab.cleave then parts[#parts+1] = 'cleave '..ab.cleave end
  for _,c in ipairs({'stun', 'bleed', 'weaken', 'focus'}) do if ab[c] then parts[#parts+1] = c end end
  if ab.ability then parts[#parts+1] = string.gsub(ab.ability, '%-', ' ') end
  return table.concat(parts, ', ')
end

-- A short label for a button or a line.
function P.label(p, c)
  if c.label then return c.label end
  local s = p.s
  local fid = s.active and s.active.figure
  local who = fid and P.figureName(p, fid) or ''
  local t = c.type
  if t=='activate' then return 'Activate '..P.figureName(p, c.figure) end
  if t=='move' then return 'Move '..who..' to '..squareName(c.to) end
  if t=='spend' then return who..': step to '..squareName(c.to) end
  if t=='strain' then return who..': suffer 1 strain for 1 more movement point' end
  if t=='attack' then return who..' attacks '..P.figureName(p, c.target)..(c.with and ' with '..string.gsub(c.with, '%-', ' ') or '') end
  if t=='attackObject' then return who..' attacks '..objectName(p, c.target) end
  if t=='interact' then
    if s.doors[c.target] then return who..' opens '..objectName(p, c.target) end
    local tok = s.tokens[c.target]
    if tok and tok.kind=='crate' then return who..' takes the crate at '..key(tok.x, tok.y) end
    return who..' uses the '..(tok and tok.kind or 'token')..(tok and (' at '..key(tok.x, tok.y)) or '')
  end
  if t=='rest' then return who..' rests' end
  if t=='recover' then return who..' recovers from being '..c.condition end
  if t=='special' then
    local name = string.gsub(c.ability, '%-', ' ')
    if c.target then return who..': '..name..' on '..P.figureName(p, c.target) end
    if c.to then return who..': '..name..' to '..squareName(c.to) end
    return who..': '..name
  end
  if t=='ordered' then
    local fig = s.pending and P.figureName(p, s.pending.figure) or 'The ordered figure'
    if c.to then return fig..' moves to '..squareName(c.to) end
    if c.target then return fig..' attacks '..P.figureName(p, c.target) end
    return fig..' stays put'
  end
  if t=='followAttack' then
    local fig = s.pending and P.figureName(p, s.pending.figure) or who
    if c.target then return fig..' attacks '..P.figureName(p, c.target) end
    return fig..' does not attack'
  end
  if t=='surges' then
    local pend = s.pending
    local f = pend and s.figures[pend.attacker]
    if not c.spend or #c.spend==0 then return 'Spend no surges' end
    local abilities = f and T.surgeAbilities(f) or {}
    local parts = {}
    for _,i in ipairs(c.spend) do parts[#parts+1] = abilities[i] and surgeText(abilities[i]) or '?' end
    return 'Surges: '..table.concat(parts, '; ')
  end
  if t=='reroll' then
    if not c.ability then return 'No reroll' end
    return 'Reroll die '..c.die..' ('..string.gsub(c.ability, '%-', ' ')..')'
  end
  if t=='cleave' then return c.target and ('Cleave into '..P.figureName(p, c.target)) or 'No cleave' end
  if t=='endOfRound' then return c.figure and (P.figureName(p, c.figure)..' self-destructs') or 'No self-destruct' end
  if t=='end' then
    if s.pending and s.pending.kind=='endOfRound' then return 'End the round' end
    return 'End '..who..'\'s activation'
  end
  return t
end

local function rollText(roll)
  local parts = {}
  for _,r in ipairs(roll or {}) do
    local face = T.DICE[r.colour].faces[r.face]
    local bits = {}
    for _,k in ipairs(T.DIE_FIELDS) do if (face[k] or 0)>0 then bits[#bits+1] = face[k]..' '..k end end
    parts[#parts+1] = r.colour..' '..(#bits>0 and table.concat(bits, ' ') or 'blank')
  end
  return table.concat(parts, ', ')
end
P.rollText = rollText

-- One plain line for a tactics log entry, or nil for the ones nobody needs to hear.
local function entryText(p, e)
  local n = function(id) return P.figureName(p, id) end
  local ev = e.event
  if ev=='move' then return n(e.figure)..' moves to '..squareName(e.to)..'.' end
  if ev=='attack' then
    p.lastRoll = {attacker=e.attacker, target=e.target, attack=e.attack, defence=e.defence}
    local result = nil
    if e.missed then result = e.accuracy<e.needed and 'out of range, a miss' or 'a miss'
    else result = e.dealt..' damage' end
    return n(e.attacker)..' attacks '..n(e.target)..'. Attack: '..rollText(e.attack)..'. Defence: '..rollText(e.defence)..'. Result: '..result..'.'
  end
  if ev=='wounded' then return n(e.figure)..' is wounded.' end
  if ev=='withdrawn' then return n(e.figure)..' withdraws from the mission.' end
  if ev=='defeated' then return n(e.figure)..' is defeated.' end
  if ev=='doorOpened' then return n(e.figure)..' opens '..objectName(p, e.door)..'.' end
  if ev=='interact' then
    if e.kind=='crate' then return n(e.figure)..' takes a crate.' end
    return n(e.figure)..' uses a '..e.kind..'.'
  end
  if ev=='rest' then return n(e.figure)..' rests.' end
  if ev=='recover' and e.condition then return n(e.figure)..' is no longer '..e.condition..'.' end
  if ev=='special' then return n(e.figure)..' uses '..string.gsub(e.ability, '%-', ' ')..'.' end
  if ev=='selfDestruct' then return n(e.figure)..' self-destructs: '..e.damage..' damage to everyone next to it.' end
  if ev=='roundEnd' then return 'Round '..e.round..' is over.' end
  if ev=='roundStart' then return 'Round '..e.round..' begins. Threat is '..(p.s.threat or 0)..'.' end
  if ev=='deployed' then return nil end
  if ev=='reinforced' then return n(e.figure)..' is reinforced.' end
  if ev=='pushed' then return n(e.by)..' pushes figures aside.' end
  if ev=='reroll' then return n(e.figure)..' rerolls a '..e.colour..' die.' end
  if ev=='cleave' then return n(e.attacker)..' cleaves '..n(e.target)..' for '..e.amount..'.' end
  return nil
end

-- Mission effects -------------------------------------------------------------------------------------------------
local apply = nil
local function freeAreaSquare(p, area)
  local list = p.s.map and IAMap.maps[p.mission.map.grid].areas[area]
  return list and list[1]
end
local function deployGroup(p, e, point, news)
  local s = p.s
  local entry = nil
  for i,r in ipairs(p.reserved) do if r.unit==e.group and not r.used then entry = r; break end end
  if not entry then news[#news+1] = 'There is no reserved '..e.group..' left to deploy.'; return end
  local spec = {id=entry.id, unit=entry.unit, side='imperial'}
  if point then spec.point = point
  elseif e.to.area then local x, y = parse(freeAreaSquare(p, e.to.area)); spec.at = {x, y}
  elseif e.to.point then spec.point = e.to.point end
  local g, why = T.deploy(s, spec)
  if not g then news[#news+1] = 'The '..(T.UNITS[entry.unit].name)..' could not deploy: '..tostring(why)..'.'; return end
  entry.used = true
  for _,fid in ipairs(g.figures) do if e.focused then s.figures[fid].conditions.focused = true end end
  local where = point and pointName(point) or (e.to.area and ('the '..string.gsub(e.to.area, '%-', ' ')) or 'the map')
  news[#news+1] = 'The Empire deploys '..(T.UNITS[entry.unit].name)..(#g.figures>1 and ' ('..#g.figures..' figures)' or '')..' at '..where..(e.focused and ', focused' or '')..'.'
end

local function decision(p, d) p.decisions[#p.decisions+1] = d end

apply = function(p, list, news)
  local s = p.s
  for _,e in ipairs(list or {}) do
    local k = e.kind
    if k=='deploy' then
      local points = e.to.points
      if points and #points>1 and e.to.choice=='imperial' then
        local options = {}
        for _,id in ipairs(points) do if p.points[id]==nil or p.points[id].active then options[#options+1] = {label='Deploy the '..(T.UNITS[e.group].name)..' at '..pointName(id), effect=e, point=id} end end
        decision(p, {by='imperial', kind='deployPoint', prompt='Where does the '..(T.UNITS[e.group].name)..' deploy?', options=options})
      else
        deployGroup(p, e, points and points[1], news)
      end
    elseif k=='setHealth' then
      for _,id in ipairs(p.objectOrder) do
        local ob = p.objects[id]
        if ob.kind==e.target and ob.attackable then ob.attackable.health = e.health end
      end
      news[#news+1] = 'Every '..e.target..' now has '..e.health..' health.'
    elseif k=='closeDoor' then
      if s.doors[e.door] then s.doors[e.door].open = false end
      if e.locked then p.lockedFor.rebel[e.door] = true; p.lockedFor.imperial[e.door] = true end
      news[#news+1] = string.gsub(objectName(p, e.door), '^%l', string.upper)..' shuts'..(e.locked and ' and locks' or '')..'.'
    elseif k=='attackable' then
      local ob = p.objects[e.target]
      if ob then ob.attackable = {by=e.by, health=e.health, defence=e.defence, fixed=e.block or 0, block=0}; ob.damage = 0; ob.destroyed = false end
      news[#news+1] = 'The Rebels may attack '..objectName(p, e.target)..': '..e.health..' health.'
    elseif k=='activatePoint' then
      if p.points[e.point] then p.points[e.point].active = true end
      news[#news+1] = string.gsub(pointName(e.point), '^%l', string.upper)..' is open to the Empire now.'
    elseif k=='choose' then
      local options = {}
      for _,o in ipairs(e.options) do options[#options+1] = {label=o.text, id=o.id, effects=o.effects} end
      decision(p, {by=e.by, kind='choose', prompt='The Imperial player chooses a response.', options=options})
    else
      p.rewards[#p.rewards+1] = e -- missionCard, credits, influence, xp: the campaign's business
    end
  end
end

-- What a fact set off: events carried out, or the ending.
local function report(p, fact, news)
  p.facts[#p.facts+1] = fact
  local fired = IAMission.notify(p.tracker, fact)
  for _,ev in ipairs(fired.events) do
    p.fired[#p.fired+1] = ev.id
    news[#news+1] = ev.text
    apply(p, ev.effects, news)
  end
  if fired.ending and not p.over then
    local en = fired.ending
    p.over = {winner=en.winner, id=en.id, text=en.text}
    p.decisions = {}
    news[#news+1] = en.text
    local effects = {}
    for _,e in ipairs(en.effects or {}) do effects[#effects+1] = e end
    for _,e in ipairs(p.mission.rewards or {}) do effects[#effects+1] = e end
    for _,e in ipairs(p.rewards) do effects[#effects+1] = e end
    p.result = {mission=p.mission.id, winner=en.winner, ending=en.id, round=fact.round or p.s.round, effects=effects,
      heroes=p.heroes, crates=p.crates, facts=p.facts}
  end
end

-- The status phase's deploy and reinforce step, as a decision for the Imperial player. Reinforcing brings a defeated
-- figure back while another of its group is on the map; a group whose every figure fell may deploy again.
local function livingIn(s, gid)
  local n = 0
  for _,id in ipairs(s.groups[gid].figures) do if s.figures[id].alive then n = n+1 end end
  return n
end
local function activePoints(p)
  local out = {}
  for _,pt in ipairs(p.mission.map.points or {}) do
    if pt.kind=='deployment' and p.points[pt.id] and p.points[pt.id].active then out[#out+1] = pt.id end
  end
  return out
end
local function statusOptions(p)
  local s = p.s
  local options = {}
  for _,gid in ipairs(s.groupOrder) do
    local g = s.groups[gid]
    if g.side=='imperial' and gid~=GHOST then
      local u = s.figures[g.figures[1]].unit
      local alive = livingIn(s, gid)
      if alive>0 and alive<#g.figures and (s.threat or 0)>=(u.reinforce or 0) then
        for _,pt in ipairs(activePoints(p)) do options[#options+1] = {label='Reinforce '..u.name..' at '..pointName(pt)..' ('..(u.reinforce or 0)..' threat)', reinforce=gid, point=pt} end
      end
    end
  end
  options[#options+1] = {label='Done: no more deploying or reinforcing', done=true}
  return options
end
local function statusDecision(p)
  if p.over then return end
  local options = statusOptions(p)
  if #options<=1 then return end
  decision(p, {by='imperial', kind='status', prompt='The status phase: the Empire may reinforce.', options=options})
end

-- Every new tactics log entry: a line to announce, and the facts for the tracker.
local function digest(p, news)
  local s = p.s
  local roundEnded = false
  while p.seen<#s.log do
    p.seen = p.seen+1
    local e = s.log[p.seen]
    local text = entryText(p, e)
    if text then news[#news+1] = text end
    if e.event=='doorOpened' then report(p, {on='doorOpened', door=e.door, round=e.round}, news) end
    if e.event=='interact' and e.kind=='crate' then
      p.crates = p.crates+1
      for _,id in ipairs(p.objectOrder) do
        local ob = p.objects[id]
        local t = s.tokens[e.token]
        if ob.kind=='crate' and t and ob.x==t.x and ob.y==t.y then ob.destroyed = true end
      end
    end
    if e.event=='roundEnd' then report(p, {on='endOfRound', round=e.round}, news); roundEnded = true end
    if (e.event=='wounded' or e.event=='withdrawn') and not p.heroesDown and T.heroesDown(s) then
      p.heroesDown = true
      report(p, {on='heroesWounded', round=e.round}, news)
    end
    if p.over then p.seen = #s.log; break end
  end
  if roundEnded then statusDecision(p) end
end

-- Attacking an object: an action. Roll the attacker's dice against the object's; surges spent by themselves.
local function attackObject(p, id, news)
  local s = p.s
  local a = s.active
  local f = s.figures[a.figure]
  local ob = p.objects[id]
  local aim = aimAt(p, f, ob)
  local w = f.unit.attack
  a.actions = a.actions-1; a.did.attack = true
  local pool = {}
  for i,c in ipairs(w.dice) do pool[i] = c end
  if f.conditions.focused then pool[#pool+1] = 'green'; f.conditions.focused = nil end
  local roll = T.rollPool(pool, p.random)
  local defence = T.rollPool(ob.attackable.defence or {}, p.random)
  local r, d = T.totals(roll), T.totals(defence)
  -- A fixed block (a defence printed as a block, with no die), then the mission's extra block beside an Imperial figure.
  local fixed, extra = ob.attackable.fixed or 0, 0
  if ob.attackable.block>0 then
    local guarded = withGhost(s, ob.x or aim.x, ob.y or aim.y, 'neutral', function()
      for _,fid in ipairs(s.order) do
        local o = s.figures[fid]
        if fid~=GHOST and o.alive and o.side=='imperial' and T.adjacent(s, fid, GHOST) then return true end
      end
      return false
    end)
    if guarded then extra = ob.attackable.block end
  end
  local block = d.block+fixed+extra
  local surges = math.max(0, r.surge-d.evade)
  local damage, accuracy, pierce = r.damage, r.accuracy+(w.accuracy or 0), w.pierce or 0
  local needed = w.type=='melee' and 0 or aim.distance
  local used = {}
  local function spendWhere(field)
    for i,ab in ipairs(T.surgeAbilities(f)) do
      if not used[i] and ab[field] and (ab.cost or 1)<=surges and not ab.strain then
        used[i] = true; surges = surges-(ab.cost or 1)
        damage = damage+(ab.damage or 0); accuracy = accuracy+(ab.accuracy or 0); pierce = pierce+(ab.pierce or 0)
        return true
      end
    end
  end
  while accuracy<needed and spendWhere('accuracy') do end
  while spendWhere('damage') do end
  while spendWhere('pierce') do end
  local missed = d.dodge>0 or accuracy<needed
  local dealt = missed and 0 or math.max(0, damage-math.max(0, block-pierce))
  p.lastRoll = {attacker=f.id, object=id, attack=roll, defence=defence}
  local name = objectName(p, id)
  local line = P.figureName(p, f.id)..' attacks '..name..'. Attack: '..rollText(roll)..'. Defence: '..(#defence>0 and rollText(defence) or (fixed>0 and 'no dice' or 'none'))..
    (fixed>0 and ', '..fixed..' fixed block' or '')..(extra>0 and ' (+'..extra..' block, an Imperial figure is next to it)' or '')..'. Result: '..(missed and 'a miss' or dealt..' damage')..'.'
  news[#news+1] = line
  if f.conditions.bleeding and f.alive then T.sufferStrain(s, f, 1, 'bleeding') end
  if not missed then
    ob.damage = ob.damage+dealt
    if ob.damage>=ob.attackable.health then
      ob.destroyed = true
      news[#news+1] = string.gsub(name, '^%l', string.upper)..' is destroyed.'
      if ob.kind=='door' and s.doors[id] then
        s.doors[id].open = true
        p.lockedFor.rebel[id] = nil
      end
      report(p, {on='destroyed', object=id, round=s.round}, news)
    else
      news[#news+1] = string.gsub(name, '^%l', string.upper)..' has '..(ob.attackable.health-ob.damage)..' health left.'
    end
  end
end

local function decide(p, option, news)
  local d = table.remove(p.decisions, 1)
  local o = d.options[option]
  if d.kind=='choose' then
    news[#news+1] = 'The Empire chooses: '..o.label
    apply(p, o.effects, news)
  elseif d.kind=='deployPoint' then
    deployGroup(p, o.effect, o.point, news)
  elseif d.kind=='status' then
    if o.done then return end
    local id, why = T.reinforce(p.s, o.reinforce, {point=o.point, pay=true})
    if id then news[#news+1] = P.figureName(p, id)..' is reinforced at '..pointName(o.point)..'. Threat is '..p.s.threat..'.'
    else news[#news+1] = 'That reinforcement could not be made: '..tostring(why)..'.' end
    p.seen = #p.s.log
    statusDecision(p)
  end
end

-- Making a choice ---------------------------------------------------------------------------------------------------
function P.act(p, choice)
  if p.over then return false, 'The mission is over.' end
  if type(choice)~='table' then return false, 'no choice given' end
  local k = choice.key or T.actionKey(choice)
  local found = nil
  for _,c in ipairs(P.legal(p)) do if c.key==k then found = c break end end
  if not found then return false, 'not a legal choice now: '..tostring(k) end
  local news = {}
  if found.type=='decide' then decide(p, found.option, news)
  elseif found.type=='attackObject' then attackObject(p, found.target, news)
  else
    local ok, why = T.act(p.s, found, {random=p.random})
    if not ok then return false, why end
  end
  digest(p, news)
  -- A figure with no actions and no movement left after an attack on an object ends its activation itself.
  local s = p.s
  if not p.over and found.type=='attackObject' and s.active and s.active.figure and s.active.actions==0 and s.active.mp==0 then
    T.act(s, {type='end'}, {random=p.random})
    digest(p, news)
  end
  for _,line in ipairs(news) do p.news[#p.news+1] = line end
  return true, news
end

-- A fact the table can't read for itself, reported by the host (the Buddy window's fact command).
function P.fact(p, fact)
  local news = {}
  fact.round = fact.round or p.s.round
  report(p, fact, news)
  return news
end

-- What everyone may see -------------------------------------------------------------------------------------------
function P.objectsView(p)
  local out = {}
  for _,id in ipairs(p.objectOrder) do
    local ob = p.objects[id]
    local v = {id=id, kind=ob.kind, at=ob.x and key(ob.x, ob.y) or nil, destroyed=ob.destroyed}
    if ob.kind=='door' then v.open = p.s.doors[id] and p.s.doors[id].open==true end
    if ob.attackable then v.health = ob.attackable.health; v.damage = ob.damage end
    out[#out+1] = v
  end
  return out
end

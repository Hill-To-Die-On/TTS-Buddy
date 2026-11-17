-- Imperial Assault: one play of a mission at the table, with Buddy as games master. Pure Lua with no Tabletop
-- Simulator calls, Lua 5.2 compatible. It runs the same steps as the offline games master (player/match.lua), but
-- choice by choice, so the table can wait for a person or for the Node side between any two of them.
--
-- A play is shaped like an IAMatch, so IAView.of(p, side) gives each side its view and Buddy's players
-- (IAImperial, and IARebel or IARebelBot) read it as they do offline:
--   p.s (the tactics state), p.mission, p.tracker, p.objects (attackable objects, in the tactics' s.objects),
--   p.activePoints, p.lockedToImperial, p.reserve (units not yet deployed), p.hand(), p.secret, p.legalFor(side).
--
-- IAPlay.new{mission=, heroes={{unit='fenn', seat='Blue'}, ...}, random=, threatLevel=} sets the mission up.
-- IAPlay.legal(p) lists every choice open now: a decision's lettered options when one waits, otherwise the tactics'
--   choices less what the mission forbids (doors locked to a side, terminals that are attacked rather than used).
-- IAPlay.chooser(p), IAPlay.chooserSeat(p) say which side and which seat chooses.
-- IAPlay.question(p) is the decision waiting, as a lettered question (IAImperial.question), or nil.
-- IAPlay.act(p, choice) applies one; it returns true and the news (lines to announce, in our own words), or false and
--   why. After every choice the facts go to the tracker (a door opening, an object destroyed, every hero wounded, the
--   end of a round) and what fires is carried out; choices it needs become decisions. An ending sets p.over and
--   p.result, which the campaign reads.
--
-- Decisions (each a lettered question, asked when it reaches the front of the queue):
--   imperial: deployPoint and deployArea (where an event's group deploys), choose (a mission's choice), threat (the
--   status phase's reinforcements and deployments, as a plan);
--   rebel: token (with three heroes, who holds the second activation token next round).
-- The status phase's step comes after the tactics' own end-of-round abilities (Self-Destruct), not before them.
IAPlay = IAPlay or {}
local P = IAPlay
local T = IATactics

local function xy(at)
  local x, y = string.match(tostring(at or ''), '^(%d+),(%d+)$')
  return tonumber(x), tonumber(y)
end
local function key(x, y) return x..','..y end
local function names(list)
  if #list<=1 then return list[1] or '' end
  return table.concat(list, ', ', 1, #list-1)..' and '..list[#list]
end
P.names = names
-- An attackable object (IATactics.addObject): a terminal or a door, in s.objects, not a figure.
local function isObject(f) return f~=nil and f.object==true end
P.isObject = isObject
-- A mission number for this play: plain, or {threatLevel=k, plus=c} and the like (IAMission.amount).
function P.amount(p, v)
  if IAMission.amount and p.tracker then return IAMission.amount(p.tracker, v) end
  return v
end

-- Names ------------------------------------------------------------------------------------------------------------
local function objectName(p, id)
  local mo = nil
  for _,m in ipairs(p.mission.map.objects or {}) do if m.id==id then mo = m end end
  if (mo and mo.kind=='door') or (p.s.map.doors[id]) then
    local leads = mo and mo.leadsTo
    return leads and ('the '..string.gsub(leads, '^%l', string.upper)..' door') or 'the door'
  end
  return 'the '..string.gsub(id, '%-', ' ')
end
P.objectName = objectName
function P.figureName(p, fid)
  local s = p.s
  if s.objects[fid] then return objectName(p, fid) end
  local f = s.figures[fid]
  if not f then return tostring(fid) end
  local g = s.groups[f.group]
  local n = f.unit.name or fid
  if #g.figures>1 then
    for i,id in ipairs(g.figures) do if id==fid then n = n..' '..i end end
  end
  return n
end
local function pointName(id) return 'the '..string.gsub(id, '%-', ' ')..' point' end
local function squareName(posKey)
  local x, y = T.parsePos(posKey)
  return key(x, y)
end
P.squareName = squareName

-- Setting up -------------------------------------------------------------------------------------------------------
-- An object figures may attack, through the tactics' own objects (IATactics.addObject, as IAMatch does): its defence
-- is the mission rule's as written, dice (defence, none when empty), a fixed block, and block added while a figure of a
-- side is next to it. A door covers every square beside it.
local function addObject(p, spec, rule)
  spec.health = P.amount(p, rule.health)
  spec.defence, spec.block, spec.by = rule.defence or {}, rule.block, rule.by or 'rebel'
  if rule.blockNextToImperial then spec.blockBeside = {side='imperial', amount=rule.blockNextToImperial} end
  local o = T.addObject(p.s, spec)
  p.objects[spec.id] = {kind=spec.kind, door=spec.door}
  return o
end

local function newGroupId(p, unit)
  local n, gid = 1, unit
  while p.s.groups[gid] do n = n+1; gid = unit..'-'..n end
  return gid
end

function P.new(o)
  local m = assert(o.mission, 'which mission?')
  local grid = assert(IAMap.maps[m.map.grid], 'no grid called '..tostring(m.map.grid))
  local setup = m.setup
  assert(type(o.heroes)=='table' and #o.heroes>=1, 'a mission needs heroes')
  local p = {mission=m, grid=grid, random=o.random or math.random, objects={}, lockedToImperial={}, lockedToRebel={},
    activePoints={}, reserve={}, cards={}, cardOrder={}, secret={rebel={}, imperial={}}, decisions={}, seatOf={}, heroes={},
    news={}, fired={}, facts={}, rewards={}, crates=0, crateSquares={}, chosen={}, result=nil, over=nil}
  local threatLevel = o.threatLevel or setup.threatLevel
  -- The tracker works out the mission's numbers ({threatLevel=k}, {heroes=k}) for this play.
  p.tracker = IAMission.new(m, {threatLevel=threatLevel, heroes=#o.heroes})
  local amount = function(v) return IAMission.amount and IAMission.amount(p.tracker, v) or v end
  local groups, count = {}, {}
  for _,unit in ipairs(setup.initial) do
    assert(T.UNITS[unit], 'unknown unit '..unit)
    count[unit] = (count[unit] or 0)+1
    local gid = count[unit]==1 and unit or unit..'-'..count[unit]
    local figs = {}
    -- Two groups of one unit list their squares group by group (IAMission.positionGroups reads either form).
    local lists = IAMission.positionGroups and IAMission.positionGroups((setup.positions or {})[unit]) or {(setup.positions or {})[unit] or {}}
    for i,at in ipairs(lists[count[unit]] or {}) do local x, y = xy(at); figs[i] = {id=gid..'-'..i, at={x, y}} end
    if #figs>0 then groups[#groups+1] = {id=gid, side='imperial', unit=unit, figures=figs} end
    p.cards[gid] = {unit=unit, group=gid}; p.cardOrder[#p.cardOrder+1] = gid
  end
  p.s = T.new{map=grid, mode='campaign', threat=(setup.threat or 0)+(amount(setup.threatGain) or 0), threatLevel=threatLevel, round=setup.round, groups=groups}
  local s = p.s
  -- Initial groups the map doesn't place go to the first active deployment point.
  for _,gid in ipairs(p.cardOrder) do
    if not s.groups[gid] then
      local pt = nil
      for _,q in ipairs(m.map.points or {}) do if q.kind=='deployment' and q.active~=false and not pt then pt = q.id end end
      assert(T.deploy(s, {id=gid, unit=p.cards[gid].unit, side='imperial', point=pt}))
    end
  end
  for i,unit in ipairs(setup.reserved or {}) do p.reserve[i] = unit end
  -- Heroes, on the free squares nearest the entrance, holding their cards (tactics/README.md, Fewer than four heroes):
  -- each of two holds Legendary (+10 health, two activations a round); each of three holds Heroic (+3 health), one of
  -- them starts with the second activation token (the Rebels choose, below), and the tactics' end-of-round window has the
  -- holder give it on. A campaign's own hero cards (o.heroCards[hero]: the record's class cards and rewards) go on too.
  local ex, ey = nil, nil
  for _,pt in ipairs(grid.points) do if pt.kind=='entrance' then ex, ey = xy(pt.at) end end
  -- A mission whose heroes deploy anywhere (Under Siege) has no entrance: they start nearest the map's reachFrom.
  if not ex and grid.reachFrom then ex, ey = xy(grid.reachFrom) end
  assert(ex, 'the grid has no entrance')
  local reward = (#o.heroes==2 and 'legendary') or (#o.heroes==3 and 'heroic') or nil
  for _,h in ipairs(o.heroes) do
    local u = assert(T.UNITS[h.unit], 'unknown hero '..tostring(h.unit))
    assert(u.hero, h.unit..' is not a hero')
    assert(T.deploy(s, {id=h.unit, unit=h.unit, side='rebel', at={ex, ey}, figures={h.unit}, activations=reward=='legendary' and 2 or 1}))
    local f = s.figures[h.unit]
    f.cards = {}
    for _,c in ipairs((o.heroCards or {})[h.unit] or {}) do f.cards[c] = true end
    if reward then f.cards[reward] = true end
    T.cardSetup(s, f)
    p.seatOf[h.unit] = h.seat
    p.heroes[#p.heroes+1] = {unit=h.unit, seat=h.seat}
  end
  -- Three heroes: which one starts with the second activation token, asked of the first Rebel seat.
  if reward=='heroic' then p.decisions[#p.decisions+1] = {by='rebel', kind='token', token=true, start=true, seat=p.heroes[1].seat} end
  for _,rule in ipairs(m.rules or {}) do
    if rule.target and rule.health then
      for _,obj in ipairs(m.map.objects or {}) do
        if obj.kind==rule.target then
          local x, y = xy(obj.at)
          if obj.kind=='door' or not x then addObject(p, {id=obj.id, kind=obj.kind, door=obj.id}, rule)
          else addObject(p, {id=obj.id, kind=obj.kind, at={x, y}}, rule) end
        end
      end
    end
    -- A door locked to one side goes to the tactics as that side's lock (IATactics reads s.allow[id][side]).
    if rule.allow then
      for id,v in pairs(rule.allow) do
        if rule.side then
          s.allow[id] = type(s.allow[id])=='table' and s.allow[id] or {}
          s.allow[id][rule.side] = v
          if rule.side=='imperial' and v==false then p.lockedToImperial[id] = true end
        else s.allow[id] = v end
      end
    end
  end
  for _,pt in ipairs(m.map.points or {}) do if pt.kind=='deployment' then p.activePoints[pt.id] = pt.active~=false end end
  s.turn = 'rebel'
  if not T.hasReady(s, 'rebel') then s.turn = 'imperial' end
  p.hand = function()
    local out = {}
    for _,cid in ipairs(p.cardOrder) do
      local card = p.cards[cid]
      local g = s.groups[card.group]
      local alive = false
      for _,fid in ipairs(g and g.figures or {}) do if s.figures[fid].alive then alive = true end end
      if g and not alive then out[#out+1] = {card=cid, unit=card.unit} end
    end
    return out
  end
  -- While a question is being built its view carries no legal choices (they would be the question's own options).
  p.legalFor = function(side)
    if p.asking then return nil end
    if P.chooser(p)==side then return P.legal(p) end
    return {}
  end
  p.seen = #s.log
  local err = P.check(p)
  assert(err==nil, err)
  return p
end

-- IATactics.check, less the one state it wrongly refuses: the tactics' own pause for Self-Destruct (a pending
-- end-of-round choice with no figure active). Recorded for the tactics session.
function P.check(p)
  local err = T.check(p.s)
  if err=='a choice is pending with no one active' and p.s.pending and p.s.pending.kind=='endOfRound' then return nil end
  return err
end


-- Seats and sides ---------------------------------------------------------------------------------------------------
function P.chooser(p)
  if p.over then return nil end
  if p.decisions[1] then return p.decisions[1].by end
  if p.s.stalled then return nil end
  return T.chooser(p.s)
end

-- The figure a choice now concerns: the defender for its rerolls, the attacker otherwise, the figure an order moves
-- (so a hero ordered by another hero is moved by its own player), the activating figure.
local function figureOfConcern(p)
  local s = p.s
  local pend = s.pending
  if pend then
    if pend.kind=='attack' then return pend.stage=='defenceRerolls' and pend.target or pend.attacker end
    -- A card window: its figure, or on the Rebels' turn in it the hero a card choice is about (Heroic's holder).
    if pend.kind=='window' and not pend.figure then
      if pend.sides and pend.sides[pend.index]=='rebel' then
        for _,c in ipairs(T.legal(s)) do if c.figure then return c.figure end end
      end
      return nil
    end
    if pend.kind=='order' then return pend.figure end
    return pend.by or pend.figure
  end
  if s.active and s.active.figure then return s.active.figure end
  if s.active then return s.active.remaining[1] end
end
P.figureOfConcern = figureOfConcern

function P.chooserSeat(p, imperialSeat)
  local side = P.chooser(p)
  if side=='imperial' then return imperialSeat or 'Black' end
  if side~='rebel' then return nil end
  local d = p.decisions[1]
  if d then return d.seat end
  local fid = figureOfConcern(p)
  return fid and p.seatOf[fid] or nil
end

function P.readySeats(p)
  local out, seen = {}, {}
  if P.chooser(p)~='rebel' or p.s.active or p.s.pending or p.decisions[1] then return out end
  for _,gid in ipairs(T.readyGroups(p.s, 'rebel')) do
    local seat = p.seatOf[gid]
    if seat and not seen[seat] then seen[seat] = true; out[#out+1] = seat end
  end
  return out
end

-- Decisions ------------------------------------------------------------------------------------------------------------
-- The tracker as a Rebel player may see it: the mission without its unrevealed events, and what has happened.
-- What the Rebels may know of the mission: the rules switched on, the endings revealed, the open points, and the events
-- that have fired. Everything else (rules switched off, endings an event reveals, closed points, the reserves, tokens
-- dealt in secret, events to come) stays out.
local function ruleOn(p, r) local on = p.tracker.rules and p.tracker.rules[r.id]; if on==nil then return r.active~=false end return on end
-- An ending is known unless the mission marks it hidden (an event reveals it, with revealEnding): IAMission.endings.
local function endingShown(p, e) return e.hidden~=true or (p.tracker.revealed or {})[e.id]==true end
P.endingShown = endingShown
function P.publicRules(p)
  local out = {}
  for _,r in ipairs(p.mission.rules or {}) do if ruleOn(p, r) and r.text then out[#out+1] = r.text end end
  return out
end
function P.publicEndings(p)
  local out = {}
  for _,e in ipairs(p.mission.endings or {}) do if endingShown(p, e) and e.text then out[#out+1] = e.text end end
  return out
end
function P.openPoints(p)
  local out = {}
  for _,pt in ipairs(p.mission.map.points or {}) do
    if pt.kind~='deployment' or p.activePoints[pt.id] then out[#out+1] = pt.id end
  end
  return out
end
function P.publicTracker(p)
  local m = p.mission
  local pub = {id=m.id, name=m.name, campaign=m.campaign, kind=m.kind, story={intro=m.story and m.story.intro}}
  pub.rules, pub.endings, pub.events = {}, {}, {}
  for _,r in ipairs(m.rules or {}) do if ruleOn(p, r) then pub.rules[#pub.rules+1] = r end end
  for _,e in ipairs(m.endings or {}) do if endingShown(p, e) then pub.endings[#pub.endings+1] = e end end
  for _,e in ipairs(m.events or {}) do if (p.tracker.fired[e.id] or 0)~=0 then pub.events[#pub.events+1] = e end end
  local map = {grid=m.map.grid, areas=m.map.areas, objects=m.map.objects, points={}}
  for _,pt in ipairs(m.map.points or {}) do if pt.kind~='deployment' or p.activePoints[pt.id] then map.points[#map.points+1] = pt end end
  pub.map = map
  pub.setup = {threat=m.setup.threat, round=m.setup.round, threatLevel=m.setup.threatLevel, heroes=m.setup.heroes, initial=m.setup.initial, positions=m.setup.positions}
  return {mission=pub, history=p.tracker.history, fired=p.tracker.fired, over=p.tracker.over}
end

local function rebelPlayer() return IARebel or IARebelBot end
local function ask(p, d)
  local side = d.by
  p.asking = true
  local ok, view = pcall(IAView.of, p, side)
  p.asking = nil
  if not ok then error(view, 0) end
  if side=='imperial' then return IAImperial.question(p.s, p.tracker, view, d.ask, p.settings) end
  local R = rebelPlayer()
  if R and R.question then return R.question(p.s, P.publicTracker(p), view, d.ask) end
  local options = {}
  for i,c in ipairs(d.ask.choices or {}) do options[i] = {id=c.id, text=c.text, letter=string.char(64+i)} end
  return {kind=d.ask.kind, text='The Rebels choose', options=options, answer='A'}
end
local function decision(p, d) p.decisions[#p.decisions+1] = d end
-- The decision waiting, with its question worked out once it reaches the front.
function P.question(p)
  local d = p.decisions[1]
  if not d then return nil end
  if d.token and not d.ask then d.ask = P.tokenAsk(p, d.start) end
  if not d.q then d.q = ask(p, d) end
  return d.q, d
end

-- Legal choices ---------------------------------------------------------------------------------------------------
local function keep(p, c, side)
  if c.type~='interact' then return true end
  local s = p.s
  if s.doors[c.target] then
    if side=='imperial' then return not p.lockedToImperial[c.target] end
    return not p.lockedToRebel[c.target]
  end
  -- A terminal the mission makes a target is attacked, not used.
  local t = s.tokens[c.target]
  if t and t.kind=='terminal' then
    for id,o in pairs(p.objects) do
      local f = s.objects[id]
      if o.kind=='terminal' and f and f.x==t.x and f.y==t.y then return false end
    end
  end
  return true
end

function P.legal(p)
  local out = {}
  if p.over then return out end
  if p.decisions[1] then
    local q = P.question(p)
    for i,o in ipairs(q.options or {}) do out[#out+1] = {type='decide', option=i, letter=o.letter, label=o.text, key='decide|'..i} end
    return out
  end
  local side = T.chooser(p.s)
  for _,c in ipairs(T.legal(p.s)) do if keep(p, c, side) then out[#out+1] = c end end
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
P.surgeText = surgeText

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
  if t=='card' then
    if c.card=='heroic' then return P.figureName(p, c.figure)..' gives the second activation token to '..P.figureName(p, c.target) end
    if not c.card then return 'Play no card now' end
    local name = string.gsub(string.gsub(c.card, '(%u)', ' %1'), '^%l', string.upper)
    return (c.figure and (P.figureName(p, c.figure)..': ') or '')..name..(c.target and (' on '..P.figureName(p, c.target)) or '')
  end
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

local function entryText(p, e)
  local n = function(id) return P.figureName(p, id) end
  local ev = e.event
  if ev=='move' then return n(e.figure)..' moves to '..squareName(e.to)..'.' end
  if ev=='attack' then
    p.lastRoll = {attacker=e.attacker, target=e.target, attack=e.attack, defence=e.defence}
    local result = nil
    if e.missed then result = e.accuracy<e.needed and 'out of range, a miss' or 'a miss'
    else result = e.dealt..' damage' end
    -- The defence: its dice, and any block that isn't on them (an object's fixed block, block beside a side).
    local rolled = 0
    for _,r in ipairs(e.defence or {}) do rolled = rolled+(T.DICE[r.colour].faces[r.face].block or 0) end
    local extra = math.max(0, (e.block or 0)-rolled)
    local defence = nil
    if #(e.defence or {})==0 then defence = 'no dice'..(extra>0 and (', '..extra..' block') or '')
    else defence = rollText(e.defence)..(extra>0 and (', plus '..extra..' block') or '') end
    return n(e.attacker)..' attacks '..n(e.target)..'. Attack: '..rollText(e.attack)..'. Defence: '..defence..'. Result: '..result..'.'
  end
  if ev=='wounded' then return n(e.figure)..' is wounded.' end
  if ev=='withdrawn' then return n(e.figure)..' withdraws from the mission.' end
  if ev=='defeated' then return n(e.figure)..' is defeated.' end
  if ev=='destroyed' then return (string.gsub(n(e.object), '^%l', string.upper))..' is destroyed.' end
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
  if ev=='reinforced' then return n(e.figure)..' is reinforced.' end
  if ev=='pushed' then return n(e.by)..' pushes figures aside.' end
  if ev=='reroll' then return n(e.figure)..' rerolls a '..e.colour..' die.' end
  if ev=='cleave' then return n(e.attacker)..' cleaves '..n(e.target)..' for '..e.amount..'.' end
  return nil
end

-- Mission effects -------------------------------------------------------------------------------------------------
-- The effects the campaign applies after the mission (IACampaign.applyResult): the only ones a result carries.
P.CAMPAIGN_EFFECTS = setmetatable({}, {__index=function(_, k)
  local kinds = IACampaign and IACampaign.CAMPAIGN_EFFECTS or {missionCard=true, forcedMission=true, credits=true,
    influence=true, xp=true, rewardCard=true, ally=true, villain=true, winCampaign=true, reward=true, forced=true}
  return kinds[k]
end})
local apply = nil
local function unitName(unit) return T.UNITS[unit] and T.UNITS[unit].name or unit end
local function deployGroup(p, e, spec, news)
  local s = p.s
  spec.id = newGroupId(p, e.group)
  spec.unit, spec.side = e.group, 'imperial'
  local g, why = T.deploy(s, spec)
  if not g then news[#news+1] = 'The '..unitName(e.group)..' could not deploy: '..tostring(why)..'.'; return end
  for i,r in ipairs(p.reserve) do if r==e.group then table.remove(p.reserve, i) break end end
  p.cards[spec.id] = {unit=e.group, group=spec.id}; p.cardOrder[#p.cardOrder+1] = spec.id
  if e.focused then for _,fid in ipairs(g.figures) do s.figures[fid].conditions.focused = true end end
  local where = spec.point and pointName(spec.point) or (e.to and e.to.area and ('the '..string.gsub(e.to.area, '%-', ' '))) or 'the map'
  news[#news+1] = 'The Empire deploys '..unitName(e.group)..(#g.figures>1 and ' ('..#g.figures..' figures)' or '')..' at '..where..(e.focused and ', focused' or '')..'.'
end

-- A door the mission makes attackable (Lockdown's resealed door): an object covering the squares beside it.
local function placeDoor(p, e)
  local s = p.s
  if not s.map.doors[e.target] or s.objects[e.target] then return end
  addObject(p, {id=e.target, kind='door', door=e.target}, {health=e.health, defence=e.defence, block=e.block, by=e.by})
  if p.lockedToRebel[e.target] then
    -- Still locked to the Rebels for opening, but open to their attacks.
    s.allow[e.target] = {rebel=false, imperial=false}
  end
end
P.placeDoor = placeDoor

apply = function(p, list, news)
  local s = p.s
  for _,e in ipairs(list or {}) do
    local k = e.kind
    if k=='deploy' then
      local to = e.to
      if to.point then deployGroup(p, e, {point=to.point}, news)
      elseif to.points then
        local live = {}
        for _,id in ipairs(to.points) do if p.activePoints[id]~=false then live[#live+1] = id end end
        if #live==1 then deployGroup(p, e, {point=live[1]}, news)
        else decision(p, {by=to.choice or 'imperial', kind='deployPoint', effect=e, ask={kind='deployPoint', points=live, unit=e.group}}) end
      elseif to.area then
        local squares = IAMission.squaresFor(p.mission, to, p.grid)
        decision(p, {by='imperial', kind='deployArea', effect=e, ask={kind='deployArea', squares=squares, unit=e.group, area=to.area}})
      end
    elseif k=='setHealth' then
      for id,o in pairs(p.objects) do if (o.kind==e.target or id==e.target) and s.objects[id] then s.objects[id].unit.health = P.amount(p, e.health) end end
      news[#news+1] = 'Every '..e.target..' now has '..P.amount(p, e.health)..' health.'
    elseif k=='closeDoor' then
      if s.doors[e.door] then s.doors[e.door].open = false end
      if e.locked then p.lockedToRebel[e.door] = true; p.lockedToImperial[e.door] = true; s.allow[e.door] = false end
      news[#news+1] = string.gsub(objectName(p, e.door), '^%l', string.upper)..' shuts'..(e.locked and ' and locks' or '')..'.'
    elseif k=='attackable' then
      placeDoor(p, e)
      news[#news+1] = 'The Rebels may attack '..objectName(p, e.target)..': '..P.amount(p, e.health)..' health.'
    elseif k=='activatePoint' then
      p.activePoints[e.point] = true
      news[#news+1] = string.gsub(pointName(e.point), '^%l', string.upper)..' is open to the Empire now.'
    elseif k=='deactivatePoint' then
      p.activePoints[e.point] = false
      news[#news+1] = string.gsub(pointName(e.point), '^%l', string.upper)..' is closed to the Empire now.'
    elseif k=='enableRule' then
      -- A rule the mission kept back until now: said as it comes into play.
      local r = IAMission.rule(p.mission, e.rule)
      if r and r.text then news[#news+1] = 'A new mission rule: '..r.text end
    elseif k=='disableRule' then
      local r = IAMission.rule(p.mission, e.rule)
      if r and r.text then news[#news+1] = 'This mission rule no longer applies: '..r.text end
    elseif k=='openDoor' or k=='removeDoor' then
      if s.doors[e.door] then s.doors[e.door].open = true end
      p.lockedToRebel[e.door] = nil; p.lockedToImperial[e.door] = nil; s.allow[e.door] = nil
      news[#news+1] = string.gsub(objectName(p, e.door), '^%l', string.upper)..' opens.'
    elseif k=='unlockDoor' then
      p.lockedToRebel[e.door] = nil; p.lockedToImperial[e.door] = nil; s.allow[e.door] = nil
    elseif k=='choose' then
      -- The tracker hands the choice back separately (with its reference); the play asks it from there.
    elseif P.CAMPAIGN_EFFECTS[k] then
      p.rewards[#p.rewards+1] = e -- missionCard, credits, influence, xp and the rest: the campaign's business
    elseif IAMission.EFFECTS[k] and IAMission.EFFECTS[k].state then
      -- the tracker's own state (counters, flags, tokens and the rest): nothing to do on the table
    elseif e.text then
      news[#news+1] = e.text -- a table effect the play can't carry out itself: said for the players to do
    end
  end
end

-- What the tracker handed back (from notify, choose or endWith): events said and carried out, endings an event reveals
-- said, the mission's choices asked through the tracker, a tie put to the side that breaks it, and the ending.
local function process(p, out, news, fact)
  if not out then return end
  if out.effects then apply(p, out.effects, news) end
  for _,ev in ipairs(out.events or {}) do
    p.fired[#p.fired+1] = ev.id
    if ev.text then news[#news+1] = ev.text end
    apply(p, ev.effects, news)
  end
  -- Endings an event revealed (revealEnding): said as they become known.
  for _,en in ipairs(out.revealed or {}) do
    if en.text then news[#news+1] = 'A new way to end the mission: '..en.text end
  end
  for _,c in ipairs(out.choices or {}) do
    local effect = {kind='choose', by=c.by, text=c.text, options=c.options}
    decision(p, {by=c.by or 'imperial', kind='choose', ref=c.ref, effect=effect, ask={kind='choose', effect=effect}})
  end
  if out.tie then
    local options = {}
    for _,id in ipairs(out.tie.endings) do
      for _,en in ipairs(p.mission.endings or {}) do if en.id==id then options[#options+1] = {id=id, text=en.text or id, effects={}} end end
    end
    local effect = {kind='choose', by=out.tie.by, text='Two endings hold at once. Which ends the mission?', options=options}
    decision(p, {by=out.tie.by, kind='ending', effect=effect, ask={kind='choose', effect=effect}})
  end
  if out.ending then
    local en = out.ending
    local round = (fact and fact.round) or p.s.round
    p.over = {winner=en.winner, id=en.id, text=en.text}
    p.decisions = {}
    if en.text then news[#news+1] = en.text end
    -- Only the campaign's effects go on: the tracker's own state and the table's are done with.
    local effects = {}
    local function add(list) for _,e in ipairs(list or {}) do if P.CAMPAIGN_EFFECTS[e.kind] then effects[#effects+1] = e end end end
    add(en.effects); add(en.rewards); add(p.rewards)
    local facts = {roundsPlayed=round, ending=en.id}
    for i,id in ipairs(p.chosen) do facts['chosen'..i] = id end
    -- As IACampaign.applyResult takes it: the tracker's campaign effects and its counters (a counted amount needs them).
    local counters = {}
    for k,v in pairs(p.tracker.counters or {}) do counters[k] = v end
    p.result = {mission=p.mission.id, winner=en.winner or 'none', ending=en.id, round=round, effects=effects,
      heroes=p.heroes, crates=p.crates, facts=facts, counters=counters}
  end
end

local function report(p, fact, news)
  if p.over then return end
  fact.round = fact.round or p.s.round
  p.facts[#p.facts+1] = fact
  process(p, IAMission.notify(p.tracker, fact), news, fact)
end
P.report = report

-- The end of a round: the mission's end-of-round facts, then the Empire's threat (a plan). With three heroes the tactics'
-- end-of-round window then has the token's holder give it on (Heroic).
local function endOfRound(p, round, news)
  report(p, {on='endOfRound', round=round}, news)
  if p.over then return end
  local points = {}
  for _,pt in ipairs(p.mission.map.points or {}) do if pt.kind=='deployment' and p.activePoints[pt.id] then points[#points+1] = pt.id end end
  decision(p, {by='imperial', kind='threat', ask={kind='threat', points=points, hand=p.hand()}})
end

-- Every new tactics log entry: a line to announce, and the facts for the tracker.
local function digest(p, news)
  local s = p.s
  while p.seen<#s.log and not p.over do
    p.seen = p.seen+1
    local e = s.log[p.seen]
    local text = entryText(p, e)
    if text then news[#news+1] = text end
    if e.event=='doorOpened' then report(p, {on='doorOpened', door=e.door, round=e.round}, news)
    elseif e.event=='destroyed' then
      -- The tactics opens a destroyed door itself (and logs it, which the doorOpened line above reports).
      local o = p.objects[e.object]
      if o and o.door then p.lockedToRebel[o.door] = nil; p.lockedToImperial[o.door] = nil; s.allow[o.door] = nil end
      report(p, {on='destroyed', object=e.object, round=e.round}, news)
    elseif (e.event=='wounded' or e.event=='withdrawn') and not p.heroesDown and T.heroesDown(s) then
      p.heroesDown = true
      report(p, {on='heroesWounded', round=e.round}, news)
    elseif e.event=='interact' and e.kind=='crate' then
      p.crates = p.crates+1
      local t = s.tokens[e.token]
      if t then p.crateSquares[key(t.x, t.y)] = true end
    elseif e.event=='roundEnd' then endOfRound(p, e.round, news) end
  end
end

-- The token question, built when it comes to the front: every living hero that didn't hold it this round.
-- start: at setup, which hero starts with it.
local function tokenAsk(p, start)
  local s = p.s
  local held = nil
  for _,h in ipairs(p.heroes) do if s.groups[h.unit].activations>1 then held = h.unit end end
  local choices = {}
  for _,h in ipairs(p.heroes) do
    local f = s.figures[h.unit]
    if f.alive and h.unit~=held then
      choices[#choices+1] = {id=h.unit, text=start and (f.unit.name..' starts with the second activation token') or ('Give the second activation token to '..f.unit.name),
        value=(f.wounded and 0 or 10)+(T.stat(f, 'health')-f.damage)}
    end
  end
  table.sort(choices, function(a, b) if a.value~=b.value then return a.value>b.value end return a.id<b.id end)
  return {kind='token', choices=choices}
end
P.tokenAsk = tokenAsk

local function decide(p, option, news)
  local q, d = P.question(p)
  table.remove(p.decisions, 1)
  local o = q.options[option]
  local s = p.s
  if d.kind=='choose' then
    news[#news+1] = (d.by=='imperial' and 'The Empire chooses: ' or 'The Rebels choose: ')..o.text
    p.chosen[#p.chosen+1] = o.id
    if d.ref then
      local out, why = IAMission.choose(p.tracker, d.ref, o.id)
      if not out then error('the mission would not take that choice: '..tostring(why), 0) end
      process(p, out, news)
    else
      apply(p, o.effects, news)
    end
  elseif d.kind=='ending' then
    news[#news+1] = 'The '..(d.by=='imperial' and 'Empire' or 'Rebels')..' choose how the mission ends.'
    process(p, IAMission.endWith(p.tracker, o.id), news)
  elseif d.kind=='deployPoint' then deployGroup(p, d.effect, {point=o.point}, news)
  elseif d.kind=='deployArea' then local x, y = xy(o.square); deployGroup(p, d.effect, {at={x, y}}, news)
  elseif d.kind=='threat' then
    for _,a in ipairs(o.actions or {}) do
      if a.kind=='reinforce' then
        local id = T.reinforce(s, a.group, {point=a.point, pay=true})
        if id then news[#news+1] = P.figureName(p, id)..' is reinforced at '..pointName(a.point)..'.' end
      elseif a.kind=='deploy' then
        local gid = newGroupId(p, a.unit)
        if T.deploy(s, {id=gid, unit=a.unit, side='imperial', point=a.point, pay=true}) then
          p.cards[a.card].group = gid
          news[#news+1] = 'The Empire deploys '..unitName(a.unit)..' at '..pointName(a.point)..'.'
        end
      end
    end
    p.seen = #s.log
    if #(o.actions or {})>0 then news[#news+1] = 'Threat is '..(s.threat or 0)..'.' end
  elseif d.kind=='token' then
    for _,h in ipairs(p.heroes) do s.groups[h.unit].activations = 1 end
    if s.groups[o.id] then s.groups[o.id].activations = 2 end
    news[#news+1] = (s.figures[o.id] and s.figures[o.id].unit.name or o.id)..' holds the second activation token.'
  end
end

-- A decision with no real choice is made at once.
local function settleDecisions(p, news)
  for _=1,20 do
    local d = p.decisions[1]
    if not d or p.over then return end
    if d.token and not d.ask then d.ask = tokenAsk(p, d.start) end
    local q = P.question(p)
    if q and #(q.options or {})>1 then return end
    if q and #(q.options or {})==1 then decide(p, 1, news) else table.remove(p.decisions, 1) end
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
  else
    local ok, why = T.act(p.s, found, {random=p.random})
    if not ok then return false, why end
  end
  digest(p, news)
  settleDecisions(p, news)
  digest(p, news)
  for _,line in ipairs(news) do p.news[#p.news+1] = line end
  return true, news
end

-- A fact the table can't read for itself, reported by the host (the Buddy window's fact command).
function P.fact(p, fact)
  local news = {}
  if fact.on=='destroyed' and p.s.objects[fact.object] then
    local o = p.s.objects[fact.object]
    if o.alive then T.harm(p.s, o, o.unit.health-o.damage, 'reported') end
    digest(p, news)
  else
    report(p, fact, news)
  end
  settleDecisions(p, news)
  return news
end

-- What everyone may see -------------------------------------------------------------------------------------------
function P.objectsView(p)
  local out = {}
  local s = p.s
  for _,mo in ipairs(p.mission.map.objects or {}) do
    local x, y = xy(mo.at)
    local v = {id=mo.id, kind=mo.kind, at=x and key(x, y) or nil, destroyed=false}
    local o = s.objects[mo.id]
    if o then
      v.health, v.damage, v.destroyed = o.unit.health, o.damage, not o.alive
      if not o.door then v.at = key(o.x, o.y) end
    end
    if mo.kind=='door' then v.open = s.doors[mo.id] and s.doors[mo.id].open==true end
    if mo.kind=='crate' and x then v.destroyed = p.crateSquares[key(x, y)]==true end
    out[#out+1] = v
  end
  return out
end

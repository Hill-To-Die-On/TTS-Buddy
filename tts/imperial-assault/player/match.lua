-- Imperial Assault offline: a mission played to its end through the tactics rules, with a player for each side and
-- Buddy's mission tracker deciding what fires. Pure Lua 5.2 with no Tabletop Simulator calls. For tests and
-- benchmarks; the live table agent runs the same steps against the table.
--
-- IAMatch.new{mission=, heroes={'fenn', ...}, activations=1, seed=, random=, settings=, rebelSettings=, ask=, check=}
--   Sets the mission up: its initial groups where the mission map shows them, each hero on the free square nearest the
--   entrance, and every object a mission rule lets the Rebels attack as an object on its square (unit.object: health
--   and defence from the rule, never activating, on the Imperial side). ask(q, side), if given, may answer a lettered
--   question (IAImperial.question) with a letter; nil keeps the rules-based answer.
-- IAMatch.legal(m)      -> the legal choices now: IATactics.legal with the mission's locks applied.
-- IAMatch.view(m, side) -> that side's view (IAView.of).
-- IAMatch.step(m)       -> asks whoever must choose, makes the choice, reports what happened to the tracker and carries
--   out what fires. false once the mission is over.
-- IAMatch.play(m)       -> plays to the end: {winner=, ending=, rounds=, choices=, time=, slowest=, questions=, ...}
--
-- Where this differs from the table, for now (each a note for the tactics or missions sessions):
-- * Attacking objects is not in the tactics rules yet, so terminals are objects standing on their squares: they take
--   the full attack rules (dice, surges, Blast, Cleave and Self-Destruct reach them, as the guide says), but no figure
--   may stop on a terminal, and a hero passing one pays 1 more as for a hostile figure. A mission's extra block (a
--   terminal next to an Imperial figure) is set on the object before every choice.
-- * The mission's doors-locked rule (allow={['atrium-door']=false}) is not passed to the tactics state: there it locks
--   the door to the Rebels as well. The lock is applied to Imperial choices here instead.
-- * Three heroes (Rules Reference, Status Phase step 4): at the end of each round the Rebels give a second activation
--   token to one hero, never the one that held it that round, so from round 2 the party has four activations. The
--   Rebel player chooses who (a 'token' question); the Heroic reward card each hero starts with is not modelled.
-- * A door the mission makes attackable stands as an object on the free doorway square with most heroes able to
--   walk to it; destroying it opens the door.
IAMatch = IAMatch or {}
local M = IAMatch
local T, E = IATactics, IAEval

local function generator(seed)
  local x = seed % 2147483646 + 1
  return function(n) x = (x*16807) % 2147483647; return x % n + 1 end
end
local function xy(at) local x, y = tostring(at):match('^(%d+),(%d+)$'); return tonumber(x), tonumber(y) end
local function clock() return os.clock and os.clock() or 0 end

local function addObject(m, id, kind, x, y, rule, extra)
  local u = {name=kind=='door' and 'Door' or 'Terminal', side='imperial', object=true, health=rule.health, speed=0,
    defence={}, traits={'object'}, abilities={}, figures=1, door=kind=='door' or nil}
  for i,c in ipairs(rule.defence or {'black'}) do u.defence[i] = c end
  u.block = rule.block  -- a fixed block, printed as a block with no die
  T.addGroup(m.s, {id=id, side='imperial', unit=u, activations=0, figures={{id=id, at={x, y}}}})
  m.objects[id] = {kind=kind, blockNext=rule.blockNextToImperial or 0, fixed=rule.block or 0}
  for k,v in pairs(extra or {}) do m.objects[id][k] = v end
end

function M.new(o)
  local mission = assert(o.mission, 'a mission')
  local grid = assert(IAMap.maps[mission.map.grid], 'the mission has no grid')
  local m = {mission=mission, grid=grid, seed=o.seed, random=o.random or generator(o.seed or 1),
    secret={rebel={}, imperial={}}, objects={}, lockedToImperial={}, activePoints={}, reserve={}, cards={}, cardOrder={},
    questions={}, rewards={}, settings=o.settings, rebelSettings=o.rebelSettings, askHook=o.ask, check=o.check,
    stats={choices={imperial=0, rebel=0}, time={imperial=0, rebel=0}, slowest={imperial=0, rebel=0}, refused=0, threatSpent=0},
    logAt=0, over=false, steps=0}
  m.players = {
    imperial = function(s, tracker, view) return IAImperial.choose(s, tracker, view, m.settings) end,
    rebel = function(s, tracker, view) return IARebelBot.choose(s, tracker, view, m.rebelSettings) end,
  }
  m.deciders = {
    imperial = function(s, tracker, view, ask) return IAImperial.question(s, tracker, view, ask, m.settings) end,
    rebel = function(s, tracker, view, ask) return IARebelBot.question(s, tracker, view, ask) end,
  }
  local setup = mission.setup
  local groups, count = {}, {}
  for _,unit in ipairs(setup.initial) do
    count[unit] = (count[unit] or 0)+1
    local gid = count[unit]==1 and unit or unit..'-'..count[unit]
    local figs = {}
    for i,at in ipairs((setup.positions or {})[unit] or {}) do
      local x, y = xy(at)
      figs[i] = {id=gid..'-'..i, at={x, y}}
    end
    groups[#groups+1] = {id=gid, side='imperial', unit=unit, figures=figs}
    m.cards[gid] = {unit=unit, group=gid}; m.cardOrder[#m.cardOrder+1] = gid
  end
  m.s = T.new{map=grid, mode='campaign', threat=setup.threat, threatLevel=setup.threatLevel, round=setup.round, groups=groups}
  local s = m.s
  local entrance
  for _,p in ipairs(grid.points or {}) do if p.kind=='entrance' then entrance = p end end
  local ex, ey = xy(entrance and entrance.at or '1,1')
  for _,h in ipairs(o.heroes or {'fenn', 'gaarkhan', 'diala'}) do
    assert(T.deploy(s, {id=h, unit=h, side='rebel', at={ex, ey}, figures={h}, activations=o.activations or 1}))
  end
  for _,rule in ipairs(mission.rules or {}) do
    if rule.target and rule.health then
      for _,obj in ipairs(mission.map.objects or {}) do
        if obj.kind==rule.target then local x, y = xy(obj.at); addObject(m, obj.id, obj.kind, x, y, rule) end
      end
    end
    if rule.allow and rule.side=='imperial' then
      for id,v in pairs(rule.allow) do if v==false then m.lockedToImperial[id] = true end end
    end
  end
  for _,p in ipairs(mission.map.points or {}) do if p.kind=='deployment' then m.activePoints[p.id] = p.active~=false end end
  for i,g in ipairs(setup.reserved or {}) do m.reserve[i] = g end
  s.turn = 'rebel'
  if not T.hasReady(s, 'rebel') then s.turn = 'imperial' end
  local err = T.check(s)
  if err then error('setting up '..mission.id..': '..err) end
  m.heroes = o.heroes or {'fenn', 'gaarkhan', 'diala'}
  m.extraToken = #m.heroes==3 and not o.activations
  m.tracker = IAMission.new(mission)
  m.legalFor = function() return m.currentLegal or M.legal(m) end
  m.hand = function()
    local out = {}
    for _,cid in ipairs(m.cardOrder) do
      local card = m.cards[cid]
      local g = s.groups[card.group]
      local alive = false
      for _,fid in ipairs(g.figures) do if s.figures[fid].alive then alive = true end end
      if not alive then out[#out+1] = {card=cid, unit=card.unit} end
    end
    return out
  end
  return m
end

function M.legal(m)
  local legal = T.legal(m.s)
  if T.chooser(m.s)~='imperial' then return legal end
  local out = {}
  for _,c in ipairs(legal) do
    if not (c.type=='interact' and m.lockedToImperial[c.target]) then out[#out+1] = c end
  end
  return out
end

function M.view(m, side)
  m.currentLegal = nil
  return IAView.of(m, side)
end

-- A terminal next to an Imperial figure gets the mission's extra block, on top of any fixed block.
local function updateObjects(m)
  local s = m.s
  for id,o in pairs(m.objects) do
    local f = s.figures[id]
    if f.alive and o.blockNext>0 then
      local guarded = false
      for _,g in ipairs(E.living(s, 'imperial', false)) do if T.adjacent(s, g.id, id) then guarded = true break end end
      f.unit.block = (o.fixed or 0)+(guarded and o.blockNext or 0)
    end
  end
end

local apply

-- Put a question to a side: its rules-based answer unless the hook gives a letter.
function M.ask(m, side, ask)
  local q = m.deciders[side](m.s, m.tracker, IAView.of(m, side), ask)
  local l = m.askHook and m.askHook(q, side) or nil
  local option = (side=='imperial' and IAImperial or IARebelBot).answer(q, l or q.answer)
  m.questions[#m.questions+1] = {side=side, kind=q.kind, answer=option and option.letter, default=q.answer, round=m.s.round}
  return option
end

local function notify(m, fact)
  if m.over then return end
  fact.round = fact.round or m.s.round
  local out = IAMission.notify(m.tracker, fact)
  for _,e in ipairs(out.events) do
    for _,eff in ipairs(e.effects or {}) do apply(m, eff) end
  end
  if out.ending then
    m.over, m.winner, m.ending, m.endRound = true, out.ending.winner, out.ending.id, fact.round
    for _,eff in ipairs(out.ending.effects or {}) do m.rewards[#m.rewards+1] = eff end
    for _,eff in ipairs(m.mission.rewards or {}) do m.rewards[#m.rewards+1] = eff end
  end
end
M.notify = notify

local function newGroupId(m, unit)
  local n, gid = 1, unit
  while m.s.groups[gid] do n = n+1; gid = unit..'-'..n end
  return gid
end

apply = function(m, e)
  local s = m.s
  if e.kind=='deploy' then
    local to = e.to
    local spec = {id=newGroupId(m, e.group), unit=e.group, side='imperial'}
    if to.point then spec.point = to.point
    elseif to.points then
      local opt = M.ask(m, to.choice or 'imperial', {kind='deployPoint', points=to.points, unit=e.group})
      spec.point = opt.point
    elseif to.area then
      local squares = IAMission.squaresFor(m.mission, to, m.grid)
      local opt = M.ask(m, 'imperial', {kind='deployArea', squares=squares, unit=e.group, area=to.area})
      local x, y = xy(opt.square)
      spec.at = {x, y}
    end
    local g = T.deploy(s, spec)
    if g then
      for i,r in ipairs(m.reserve) do if r==e.group then table.remove(m.reserve, i) break end end
      m.cards[spec.id] = {unit=e.group, group=spec.id}; m.cardOrder[#m.cardOrder+1] = spec.id
      if e.focused then for _,fid in ipairs(g.figures) do s.figures[fid].conditions.focused = true end end
    else m.stats.refused = m.stats.refused+1 end
  elseif e.kind=='setHealth' then
    for id,o in pairs(m.objects) do if o.kind==e.target then s.figures[id].unit.health = e.health end end
  elseif e.kind=='closeDoor' then
    if s.doors[e.door] then
      s.doors[e.door].open = false
      if e.locked then s.allow[e.door] = false end
    end
  elseif e.kind=='attackable' then
    local door = s.map.doors[e.target]
    if door and not s.figures[e.target] then
      local starts = {}
      for _,h in ipairs(E.living(s, 'rebel')) do for _,sq in ipairs(T.squaresOf(h)) do starts[#starts+1] = sq end end
      local occ = T.occupancy(s)
      local best, bestN
      local squares = {}
      for k in pairs(door.squares) do squares[#squares+1] = k end
      table.sort(squares)
      for _,k in ipairs(squares) do
        if not occ[k] then
          local n = 0
          for _,h in ipairs(E.living(s, 'rebel')) do if E.walk(s, T.squaresOf(h), false)[k] then n = n+1 end end
          if not best or n>bestN then best, bestN = k, n end
        end
      end
      if not best then
        local dist = E.counts(s, (function() local l = {} for _,k in ipairs(squares) do local x, y = xy(k); l[#l+1] = {x, y} end return l end)())
        local spots = {}
        for k,d in pairs(dist) do
          local sq = s.map.squares[k]
          if not occ[k] and sq and sq.terrain~='blocking' and sq.terrain~='impassable' then spots[#spots+1] = {k=k, d=d} end
        end
        table.sort(spots, function(a, b) if a.d~=b.d then return a.d<b.d end return a.k<b.k end)
        best = spots[1] and spots[1].k
      end
      if best then
        local x, y = xy(best)
        addObject(m, e.target, 'door', x, y, {health=e.health, defence=e.defence}, {door=e.target})
      end
    end
  elseif e.kind=='activatePoint' then
    m.activePoints[e.point] = true
  elseif e.kind=='choose' then
    local opt = M.ask(m, e.by, {kind='choose', effect=e})
    if opt then for _,x in ipairs(opt.effects or {}) do apply(m, x) end end
    m.chosen = m.chosen or {}
    m.chosen[#m.chosen+1] = opt and opt.id
  else
    m.rewards[#m.rewards+1] = e
  end
end

-- Three heroes: the second activation token moves on to another hero at the end of the round.
local function passToken(m)
  local s = m.s
  local held
  local choices = {}
  for _,h in ipairs(m.heroes) do
    local g, f = s.groups[h], s.figures[h]
    if g.activations>1 then held = h end
    g.activations = 1
  end
  for _,h in ipairs(m.heroes) do
    local f = s.figures[h]
    if f.alive and h~=held then
      choices[#choices+1] = {id=h, text='Give the second activation token to '..f.unit.name,
        value=(f.wounded and 0 or 10)+E.left(f)}
    end
  end
  if #choices==0 then return end
  table.sort(choices, function(a, b) if a.value~=b.value then return a.value>b.value end return a.id<b.id end)
  local opt = M.ask(m, 'rebel', {kind='token', choices=choices})
  local id = opt and opt.id or choices[1].id
  s.groups[id].activations = 2
end

-- The status phase's deploy-and-reinforce step, then the mission's end of round.
local function statusPhase(m, round)
  if m.over then return end
  local s = m.s
  local points = {}
  for _,p in ipairs(m.mission.map.points or {}) do if p.kind=='deployment' and m.activePoints[p.id] then points[#points+1] = p.id end end
  local plan = M.ask(m, 'imperial', {kind='threat', points=points, hand=m.hand()})
  for _,a in ipairs((plan and plan.actions) or {}) do
    local before = s.threat or 0
    if a.kind=='reinforce' then
      if not T.reinforce(s, a.group, {point=a.point, pay=true}) then m.stats.refused = m.stats.refused+1 end
    elseif a.kind=='deploy' then
      local gid = newGroupId(m, a.unit)
      if T.deploy(s, {id=gid, unit=a.unit, side='imperial', point=a.point, pay=true}) then m.cards[a.card].group = gid
      else m.stats.refused = m.stats.refused+1 end
    end
    m.stats.threatSpent = m.stats.threatSpent+before-(s.threat or 0)
  end
  notify(m, {on='endOfRound', round=round})
  if m.extraToken and not m.over then passToken(m) end
end

-- Report what the last choice did: doors opened, objects destroyed, every hero wounded.
local function scan(m)
  local s = m.s
  while m.logAt<#s.log and not m.over do
    m.logAt = m.logAt+1
    local e = s.log[m.logAt]
    if e.event=='doorOpened' then notify(m, {on='doorOpened', door=e.door, round=e.round})
    elseif e.event=='defeated' and m.objects[e.figure] then
      local o = m.objects[e.figure]
      if o.door then s.doors[o.door].open = true; s.allow[o.door] = nil end
      notify(m, {on='destroyed', object=e.figure, round=e.round})
    elseif (e.event=='wounded' or e.event=='withdrawn') and not m.heroesDownSent and T.heroesDown(s) then
      m.heroesDownSent = true
      notify(m, {on='heroesWounded', round=e.round})
    end
  end
end

function M.step(m)
  if m.over then return false end
  local s = m.s
  updateObjects(m)
  scan(m)
  if m.over then return false end
  local side = T.chooser(s)
  local legal = M.legal(m)
  if #legal==0 then m.over, m.stalled = true, true; return false end
  m.currentLegal = legal
  local view = IAView.of(m, side)
  local t0 = clock()
  local c = m.players[side](s, m.tracker, view)
  local dt = clock()-t0
  m.currentLegal = nil
  m.stats.choices[side] = m.stats.choices[side]+1
  m.stats.time[side] = m.stats.time[side]+dt
  if dt>m.stats.slowest[side] then m.stats.slowest[side] = dt end
  local ok, why = T.act(s, c, {random=m.random, endOfRound=function(_, round)
    scan(m)
    statusPhase(m, round)
  end})
  if not ok then error(side..' chose '..tostring(c and c.key)..' in round '..s.round..': '..tostring(why)) end
  m.steps = m.steps+1
  scan(m)
  if m.check then
    local err = T.check(s)
    -- IATactics.check refuses the end-of-round pause for Self-Destruct (a pending choice with no figure active), which
    -- the rules themselves make: a note for the tactics session.
    if err=='a choice is pending with no one active' and s.pending and s.pending.kind=='endOfRound' then err = nil end
    if err then error('after '..c.key..': '..err) end
  end
  return not m.over
end

function M.play(m, limit)
  limit = limit or 5000
  while M.step(m) do
    if m.steps>=limit then m.over, m.stalled = true, true break end
  end
  local s = m.s
  local terminals, heroesWounded, defeated = 0, 0, 0
  for id,o in pairs(m.objects) do if o.kind~='door' and s.figures[id].alive then terminals = terminals+1 end end
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if T.isHero(f) and (f.wounded or not f.alive) then heroesWounded = heroesWounded+1 end
    if f.side=='imperial' and not f.alive and not E.isObject(f) then defeated = defeated+1 end
  end
  return {winner=m.winner, ending=m.ending, rounds=m.endRound or s.round, stalled=m.stalled, steps=m.steps,
    choices=m.stats.choices, time=m.stats.time, slowest=m.stats.slowest, questions=m.questions, chosen=m.chosen,
    objectsLeft=terminals, heroesWounded=heroesWounded, imperialDefeated=defeated, threatSpent=m.stats.threatSpent,
    refused=m.stats.refused, seed=m.seed}
end

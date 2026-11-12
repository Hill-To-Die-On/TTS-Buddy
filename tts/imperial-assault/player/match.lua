-- Imperial Assault offline: a mission played to its end through the tactics rules, with a player for each side and
-- Buddy's mission tracker deciding what fires. Pure Lua 5.2 with no Tabletop Simulator calls. For tests and
-- benchmarks; the live table agent runs the same steps against the table.
--
-- IAMatch.new{mission=, heroes={'fenn', ...}, activations=, seed=, random=, settings=, rebelSettings=, rebels=, ask=,
--   accept=, check=}
--   Sets the mission up: its initial groups where the mission map shows them, each hero on the free square nearest the
--   entrance, every object a mission rule lets figures attack (IATactics.addObject), and the mission's door locks.
--   rebels, if given, splits the heroes between Rebel players: {{id=, kind='buddy'|'person'|'script', heroes={...},
--   choose=fn}, ...}. 'buddy' is the Rebel Buddy (IARebel, a teammate who proposes before touching another player's
--   hero); 'person' is a scripted stand-in for a person (IARebelBot on its own heroes, saying yes to proposals unless
--   accept=false). Left out, one scripted player plays every hero. ask(q, side), if given, may answer a lettered
--   question with a letter; nil keeps the rules-based answer.
-- IAMatch.legal(m)      -> the legal choices now (IATactics.legal).
-- IAMatch.view(m, side) -> that side's view (IAView.of).
-- IAMatch.step(m)       -> asks whoever must choose, makes the choice, reports what happened to the tracker and carries
--   out what fires. false once the mission is over.
-- IAMatch.play(m)       -> plays to the end: {winner=, ending=, rounds=, choices=, time=, slowest=, questions=, ...}
--
-- Heroes' activations, by the Rules Reference: with two heroes each hero has two activations a round; with three, at the
-- end of each round the Rebels give a second activation token to one hero, never the one that held it that round, so
-- from round 2 the party has four activations (a 'token' question; the Heroic and Legendary reward cards are not
-- modelled). A mission's doors-locked rule for one side goes to the tactics state as allow[door] = {[side]=false}.
IAMatch = IAMatch or {}
local M = IAMatch
local T, E = IATactics, IAEval

local function generator(seed)
  local x = seed % 2147483646 + 1
  return function(n) x = (x*16807) % 2147483647; return x % n + 1 end
end
local function xy(at) local x, y = tostring(at):match('^(%d+),(%d+)$'); return tonumber(x), tonumber(y) end
local function clock() return os.clock and os.clock() or 0 end

local function addObject(m, spec)
  local o = T.addObject(m.s, spec)
  m.objects[spec.id] = {kind=spec.kind, door=spec.door}
  return o
end

function M.new(o)
  local mission = assert(o.mission, 'a mission')
  local grid = assert(IAMap.maps[mission.map.grid], 'the mission has no grid')
  local m = {mission=mission, grid=grid, seed=o.seed, random=o.random or generator(o.seed or 1),
    secret={rebel={}, imperial={}}, objects={}, lockedToImperial={}, activePoints={}, reserve={}, cards={}, cardOrder={},
    questions={}, rewards={}, settings=o.settings, rebelSettings=o.rebelSettings, askHook=o.ask, check=o.check,
    accept=o.accept~=false, revealed={},
    stats={choices={imperial=0, rebel=0}, time={imperial=0, rebel=0}, slowest={imperial=0, rebel=0}, refused=0, threatSpent=0,
      proposals=0, declined=0, waits=0, byController={}},
    logAt=0, over=false, steps=0}
  m.players = {
    imperial = function(s, tracker, view) return IAImperial.choose(s, tracker, view, m.settings) end,
    rebel = function(rv) return IARebelBot.choose(rv, m.rebelSettings) end,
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
  local entrance = nil
  for _,p in ipairs(grid.points or {}) do if p.kind=='entrance' then entrance = p end end
  local ex, ey = xy(entrance and entrance.at or '1,1')
  local heroes = o.heroes or {'fenn', 'gaarkhan', 'diala'}
  local activations = o.activations or (#heroes==2 and 2 or 1)
  for _,h in ipairs(heroes) do
    assert(T.deploy(s, {id=h, unit=h, side='rebel', at={ex, ey}, figures={h}, activations=activations}))
  end
  for _,rule in ipairs(mission.rules or {}) do
    if rule.target and rule.health then
      for _,obj in ipairs(mission.map.objects or {}) do
        if obj.kind==rule.target then
          local x, y = xy(obj.at)
          addObject(m, {id=obj.id, kind=obj.kind, at={x, y}, health=rule.health, defence=rule.defence, block=rule.block, by=rule.by or 'rebel',
            blockBeside=rule.blockNextToImperial and {side='imperial', amount=rule.blockNextToImperial} or nil})
        end
      end
    end
    if rule.allow then
      for id,v in pairs(rule.allow) do
        if rule.side then
          s.allow[id] = type(s.allow[id])=='table' and s.allow[id] or {}
          s.allow[id][rule.side] = v
          if rule.side=='imperial' and v==false then m.lockedToImperial[id] = true end
        else s.allow[id] = v end
      end
    end
  end
  for _,p in ipairs(mission.map.points or {}) do if p.kind=='deployment' then m.activePoints[p.id] = p.active~=false end end
  for i,g in ipairs(setup.reserved or {}) do m.reserve[i] = g end
  s.turn = 'rebel'
  if not T.hasReady(s, 'rebel') then s.turn = 'imperial' end
  local err = T.check(s)
  if err then error('setting up '..mission.id..': '..err) end
  m.heroes = heroes
  m.extraToken = #m.heroes==3 and not o.activations
  -- Who plays which hero.
  m.rebels = {}
  m.controllerOf = {}
  for i,r in ipairs(o.rebels or {{id='rebels', kind='script', heroes=heroes}}) do
    local ctrl = {id=r.id or ('rebel-'..i), kind=r.kind or 'script', heroes=r.heroes, choose=r.choose}
    if not ctrl.choose then
      if ctrl.kind=='buddy' then ctrl.choose = function(rv) return IARebel.choose(rv, m.rebelSettings) end
      elseif o.rebels then ctrl.choose = function(rv) return IARebelBot.choose(rv) end
      else ctrl.choose = function(rv) return m.players.rebel(rv) end end
    end
    m.rebels[i] = ctrl
    for _,h in ipairs(ctrl.heroes) do m.controllerOf[h] = ctrl end
    m.stats.byController[ctrl.id] = {kind=ctrl.kind, heroes=ctrl.heroes, choices=0, proposals=0, accepted=0, waits=0}
  end
  m.nextController = 1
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

function M.legal(m) return T.legal(m.s) end

function M.view(m, side)
  m.currentLegal = nil
  return IAView.of(m, side)
end

local apply = nil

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
  for _,e in ipairs(out.events) do m.revealed[#m.revealed+1] = {id=e.id, text=e.text} end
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
    for id,o in pairs(m.objects) do if o.kind==e.target and s.objects[id] then s.objects[id].unit.health = e.health end end
  elseif e.kind=='closeDoor' then
    if s.doors[e.door] then
      s.doors[e.door].open = false
      if e.locked then s.allow[e.door] = false end
    end
  elseif e.kind=='attackable' then
    if s.map.doors[e.target] and not s.objects[e.target] then
      addObject(m, {id=e.target, kind='door', door=e.target, health=e.health, defence=e.defence, block=e.block, by=e.by or 'rebel'})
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
  local held = nil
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
    elseif e.event=='destroyed' then
      notify(m, {on='destroyed', object=e.object, round=e.round})
    elseif (e.event=='wounded' or e.event=='withdrawn') and not m.heroesDownSent and T.heroesDown(s) then
      m.heroesDownSent = true
      notify(m, {on='heroesWounded', round=e.round})
    end
  end
end

-- A Rebel player's view: the redacted copy (IAView.rebel), with which heroes are its own and which belong to the other
-- players. Built from the state and the tracker only, never from the match's reserves, hand or Imperial secrets.
local function rebelView(m, ctrl, legal, extra)
  local opts = {legal=legal, own={}, partners={}, script=ctrl.kind~='buddy', declined={}, revealed=m.revealed,
    secret=m.secret.rebel}
  for _,h in ipairs(ctrl.heroes) do opts.own[#opts.own+1] = h end
  for _,h in ipairs(m.heroes) do if m.controllerOf[h]~=ctrl then opts.partners[#opts.partners+1] = h end end
  for k,v in pairs(extra or {}) do opts[k] = v end
  return IAView.rebel(m.s, m.tracker, opts)
end

-- Ask one Rebel player. A proposal (the Rebel Buddy wanting to move or use another player's hero) goes to the player
-- whose hero it is: a scripted person says yes unless the match was set up with accept=false, and a no means asking
-- again with that choice declined.
local function askRebel(m, ctrl, legal, extra)
  if m.beforeRebel then m.beforeRebel(ctrl) end
  local ok, out = pcall(function()
    local view = rebelView(m, ctrl, legal, extra)
    local st = m.stats.byController[ctrl.id]
    for _=1,#legal+1 do
      local r = ctrl.choose(view)
    st.choices = st.choices+1
      if r and r.type=='propose' then
        m.stats.proposals = m.stats.proposals+1; st.proposals = st.proposals+1
        if m.accept then st.accepted = st.accepted+1; return r.choice end
        m.stats.declined = m.stats.declined+1
        view.declined[r.choice.key] = true
      else
        return r
      end
    end
    return legal[#legal]
  end)
  if m.afterRebel then m.afterRebel(ctrl) end
  if not ok then error(out, 0) end
  return out
end

-- Whose Rebel choice is it? The player of the hero it concerns; for which hero activates next, each player in turn is
-- offered its own heroes, and the Rebel Buddy may wait for the other player to go first.
function M.rebelChoice(m, legal)
  local s = m.s
  if #m.rebels==1 then return askRebel(m, m.rebels[1], legal) end
  local hero = IARebel.concerns(s)
  if hero then return askRebel(m, m.controllerOf[hero] or m.rebels[1], legal) end
  local n = #m.rebels
  local ready = {}
  for i=0,n-1 do
    local idx = (m.nextController+i-1)%n+1
    local ctrl = m.rebels[idx]
    local own = {}
    for _,c in ipairs(legal) do if c.type=='activate' and m.controllerOf[c.figure]==ctrl then own[#own+1] = c end end
    if #own>0 then ready[#ready+1] = {idx=idx, ctrl=ctrl, own=own} end
  end
  for i,r in ipairs(ready) do
    local c = askRebel(m, r.ctrl, r.own, {mustAct=i==#ready})
    if c and c.type~='wait' then m.nextController = r.idx%n+1; return c end
    m.stats.waits = m.stats.waits+1
    m.stats.byController[r.ctrl.id].waits = m.stats.byController[r.ctrl.id].waits+1
  end
  return ready[1] and ready[1].own[1] or legal[1]
end

function M.step(m)
  if m.over then return false end
  local s = m.s
  scan(m)
  if m.over then return false end
  local side = T.chooser(s)
  local legal = M.legal(m)
  if #legal==0 then m.over, m.stalled = true, true; return false end
  m.currentLegal = legal
  local t0 = clock()
  local c = nil
  if side=='rebel' then c = M.rebelChoice(m, legal)
  else c = m.players[side](s, m.tracker, IAView.of(m, side)) end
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
  for id,o in pairs(m.objects) do if o.kind~='door' and s.objects[id] and s.objects[id].alive then terminals = terminals+1 end end
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if T.isHero(f) and (f.wounded or not f.alive) then heroesWounded = heroesWounded+1 end
    if f.side=='imperial' and not f.alive and not E.isObject(f) then defeated = defeated+1 end
  end
  return {winner=m.winner, ending=m.ending, rounds=m.endRound or s.round, stalled=m.stalled, steps=m.steps,
    choices=m.stats.choices, time=m.stats.time, slowest=m.stats.slowest, questions=m.questions, chosen=m.chosen,
    objectsLeft=terminals, heroesWounded=heroesWounded, imperialDefeated=defeated, threatSpent=m.stats.threatSpent,
    refused=m.stats.refused, seed=m.seed, proposals=m.stats.proposals, declined=m.stats.declined, waits=m.stats.waits,
    byController=m.stats.byController}
end

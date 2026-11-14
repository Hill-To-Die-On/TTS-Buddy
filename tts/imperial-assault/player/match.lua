-- Imperial Assault offline: a mission played to its end through the tactics rules, with a player for each side and
-- Buddy's mission tracker deciding what fires. Pure Lua 5.2 with no Tabletop Simulator calls. For tests and
-- benchmarks; the live table agent runs the same steps against the table.
--
-- IAMatch.new{mission=, heroes={'fenn', ...}, activations=, seed=, random=, settings=, rebelSettings=, rebels=, ask=,
--   accept=, check=, threatLevel=, heroCards={hero={card, ...}}, imperialCards={...}, attachments={[card]=unitId}}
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
  if m.s.objects[spec.id] then return m.s.objects[spec.id] end
  local o = T.addObject(m.s, spec)
  m.objects[spec.id] = {kind=spec.kind, door=spec.door}
  return o
end

-- An object a rule (or an effect) lets figures attack: a terminal or token on its square, a door on its doorway (the
-- tactics stand a door on every square sharing an edge with it). Numbers are worked out for this play.
local function attackableObject(m, obj, rule)
  local amount = m.amount or function(v) return v end
  local beside = nil
  local b = rule.blockNextTo or rule.blockNextToImperial
  if type(b)=='number' then beside = {side='imperial', amount=b}
  elseif type(b)=='table' then beside = {side=b.side or 'imperial', amount=b.amount or 1} end
  local spec = {id=obj.id, kind=obj.kind, health=amount(rule.health), defence=rule.defence or (rule.block and {} or {'black'}),
    block=rule.block, by=rule.by or 'rebel', blockBeside=beside}
  if obj.kind=='door' or m.s.map.doors[obj.id] then
    if not m.s.map.doors[obj.id] then return end
    spec.door = obj.id; spec.kind = 'door'
  else
    local x, y = xy(obj.at)
    if not x then return end
    spec.at = {x, y}
  end
  return addObject(m, spec)
end

-- Which doors a rule or effect names: 'all', a list, or one id.
local function doorsNamed(m, doors)
  local out = {}
  if doors=='all' or doors==nil then
    for _,obj in ipairs(m.mission.map.objects or {}) do if obj.kind=='door' and m.s.map.doors[obj.id] then out[#out+1] = obj.id end end
  elseif type(doors)=='table' then for _,id in ipairs(doors) do out[#out+1] = id end
  else out[1] = doors end
  return out
end
local function lock(m, id, to)
  local s = m.s
  if not s.doors[id] then return end
  if to=='rebel' or to=='imperial' then
    s.allow[id] = type(s.allow[id])=='table' and s.allow[id] or {}
    s.allow[id][to] = false
    if to=='imperial' then m.lockedToImperial[id] = true end
  else
    s.allow[id] = false; m.lockedToImperial[id] = true
  end
end
local function unlock(m, id) m.s.allow[id] = nil; m.lockedToImperial[id] = nil end

-- A standing rule the tactics state needs to know: attackable objects, locked doors, and allow tables.
function M.applyRule(m, rule)
  if rule.active==false then return end
  local kind = rule.kind or ((rule.target and rule.health) and 'attackable') or nil
  if kind=='attackable' then
    for _,obj in ipairs(m.mission.map.objects or {}) do
      if obj.kind==rule.target or obj.id==rule.target then attackableObject(m, obj, rule) end
    end
  elseif kind=='locked' then
    for _,id in ipairs(doorsNamed(m, rule.doors)) do lock(m, id, rule.to) end
  end
  if rule.allow then
    for id,v in pairs(rule.allow) do
      if rule.side and rule.kind==nil then
        m.s.allow[id] = type(m.s.allow[id])=='table' and m.s.allow[id] or {}
        m.s.allow[id][rule.side] = v
        if rule.side=='imperial' and v==false then m.lockedToImperial[id] = true end
      else m.s.allow[id] = v end
    end
  end
end

function M.new(o)
  local mission = assert(o.mission, 'a mission')
  local grid = assert(IAMap.maps[mission.map.grid], 'the mission has no grid')
  local m = {mission=mission, grid=grid, seed=o.seed, random=o.random or generator(o.seed or 1),
    secret={rebel={}, imperial={}}, objects={}, lockedToImperial={}, activePoints={}, reserve={}, cards={}, cardOrder={},
    questions={}, rewards={}, settings=o.settings, rebelSettings=o.rebelSettings, askHook=o.ask, check=o.check,
    accept=o.accept~=false, revealed={}, pendingFacts={}, escaped={}, done={},
    stats={choices={imperial=0, rebel=0}, time={imperial=0, rebel=0}, slowest={imperial=0, rebel=0}, refused=0, threatSpent=0,
      proposals=0, declined=0, waits=0, byController={}, unsupported={}},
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
  local heroes = o.heroes or {'fenn', 'gaarkhan', 'diala'}
  local threatLevel = o.threatLevel or setup.threatLevel
  -- The tracker works out the mission's numbers ({threatLevel=k}, {heroes=k}) for this play (as agent/play.lua does).
  m.tracker = IAMission.new(mission, {threatLevel=threatLevel, heroes=#heroes, activations=o.activations, grid=grid})
  local function amount(v) return IAMission.amount(m.tracker, v) end
  m.amount = amount
  local groups, count = {}, {}
  local built = T.buildMap(grid)
  -- Does a footprint fit on the board, every square there and one a figure may stand on?
  local function fits(x, y, w, h)
    for dx=0,w-1 do for dy=0,h-1 do
      local sq = built.squares[(x+dx)..','..(y+dy)]
      if not sq or sq.terrain=='blocking' or sq.terrain=='impassable' then return false end
    end end
    return true
  end
  local nearest = {}
  for _,unit in ipairs(setup.initial or {}) do
    count[unit] = (count[unit] or 0)+1
    local gid = count[unit]==1 and unit or unit..'-'..count[unit]
    local figs = {}
    local size = (T.UNITS[unit] and T.UNITS[unit].size) or {1, 1}
    -- Two groups of one unit list their squares group by group (IAMission.positionGroups reads either form).
    local lists = IAMission.positionGroups((setup.positions or {})[unit])
    local misfit = nil
    for i,at in ipairs(lists[count[unit]] or {}) do
      local x, y = xy(at)
      -- A large figure that doesn't fit as listed is turned a quarter; failing that the group deploys nearest there.
      if fits(x, y, size[1], size[2]) then figs[i] = {id=gid..'-'..i, at={x, y}}
      elseif fits(x, y, size[2], size[1]) then figs[i] = {id=gid..'-'..i, at={x, y}, w=size[2], h=size[1]}
      else misfit = {x, y} end
    end
    if misfit then nearest[gid] = misfit; figs = {} end
    if #figs>0 then groups[#groups+1] = {id=gid, side='imperial', unit=unit, figures=figs} end
    m.cards[gid] = {unit=unit, group=gid}; m.cardOrder[#m.cardOrder+1] = gid
  end
  m.s = T.new{map=grid, mode='campaign', threat=(setup.threat or 0)+(amount(setup.threatGain) or 0), threatLevel=threatLevel,
    round=setup.round, groups=groups, imperialCards=o.imperialCards, attachments=o.attachments}
  local s = m.s
  -- Initial groups the map doesn't place go to the first active deployment point.
  for _,gid in ipairs(m.cardOrder) do
    if not s.groups[gid] then
      local pt = nil
      for _,q in ipairs(mission.map.points or {}) do if q.kind=='deployment' and q.active~=false and not pt then pt = q.id end end
      if nearest[gid] then assert(T.deploy(s, {id=gid, unit=m.cards[gid].unit, side='imperial', at=nearest[gid]}))
      elseif pt then assert(T.deploy(s, {id=gid, unit=m.cards[gid].unit, side='imperial', point=pt})) end
    end
  end
  -- Heroes, on the free squares nearest the entrance; a mission with no entrance (Under Siege) uses the map's reachFrom.
  local ex, ey = nil, nil
  for _,q in ipairs(grid.points or {}) do if q.kind=='entrance' then ex, ey = xy(q.at) end end
  if not ex and grid.reachFrom then ex, ey = xy(grid.reachFrom) end
  assert(ex, mission.id..': the grid has no entrance')
  local activations = o.activations or (#heroes==2 and 2 or 1)
  -- A smaller party's reward card (Rules Reference, Reward Cards): two heroes each claim Legendary (+10 health, a second
  -- activation token every mission), three heroes Heroic (+3 health, one second token passed round); partyRewards=false
  -- leaves them out.
  local reward = nil
  if o.partyRewards~=false then reward = (#heroes==2 and 'legendary') or (#heroes==3 and 'heroic') or nil end
  for _,h in ipairs(heroes) do
    assert(T.deploy(s, {id=h, unit=h, side='rebel', at={ex, ey}, figures={h}, activations=activations}))
    -- The hero's class cards from the campaign record (o.heroCards[hero]) and its reward card, set up as the tactics
    -- set them up.
    local cards = {}
    for _,c in ipairs((o.heroCards and o.heroCards[h]) or {}) do cards[#cards+1] = c end
    local has = false
    for _,c in ipairs(cards) do if c==reward then has = true end end
    if reward and not has then cards[#cards+1] = reward end
    if #cards>0 then
      local f = s.figures[h]
      f.cards = {}
      for _,c in ipairs(cards) do f.cards[c] = true end
      T.cardSetup(s, f)
    end
  end
  m.partyReward = reward
  -- The mission's own tokens (the formula, the spice) are on the table too, as tactics tokens a figure may interact
  -- with. A face-down token shows neither its kind nor its colour.
  for _,t in ipairs(mission.tokens or {}) do
    local x, y = xy(t.at)
    if x and not s.tokens[t.id] and s.map.squares[x..','..y] then
      s.tokens[t.id] = {id=t.id, kind=t.facedown and 'token' or (t.kind or 'token'), colour=not t.facedown and t.colour or nil,
        x=x, y=y, active=true}
      s.tokenOrder[#s.tokenOrder+1] = t.id
    end
  end
  for _,rule in ipairs(mission.rules or {}) do M.applyRule(m, rule) end
  for _,q in ipairs(mission.map.points or {}) do if q.kind=='deployment' then m.activePoints[q.id] = q.active~=false end end
  for i,g in ipairs(setup.reserved or {}) do m.reserve[i] = g end
  s.turn = 'rebel'
  if not T.hasReady(s, 'rebel') then s.turn = 'imperial' end
  local err = T.check(s)
  if err then error('setting up '..mission.id..': '..err) end
  m.heroes = heroes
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
  IAMission.attach(m.tracker, s, grid)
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
  -- Heroic: at the start of the mission the Rebels give one hero the second activation token (the tactics pass it on at
  -- the end of each round). The scripted pick is the hero with most health left.
  if reward=='heroic' and not o.activations then
    local choices = {}
    for _,h in ipairs(heroes) do
      local f = s.figures[h]
      choices[#choices+1] = {id=h, text='Give the second activation token to '..f.unit.name, value=E.left(f)}
    end
    table.sort(choices, function(x, y) if x.value~=y.value then return x.value>y.value end return x.id<y.id end)
    local opt = M.ask(m, 'rebel', {kind='token', choices=choices})
    s.groups[(opt and opt.id) or choices[1].id].activations = 2
  end
  -- The setup's own effects and token deals, carried out now that everyone is seated.
  M.absorb(m, IAMission.start(m.tracker, {random=m.random}))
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

-- What the tracker hands back (from notify, choose, start or endWith): events revealed, effects to carry out on the
-- table, choices to put to a side (answered through IAMission.choose), a tie between endings, and the ending.
function M.absorb(m, out)
  if not out then return end
  for _,e in ipairs(out.events or {}) do
    m.revealed[#m.revealed+1] = {id=e.id, text=e.text}
    for _,eff in ipairs(e.effects or {}) do apply(m, eff) end
  end
  for _,eff in ipairs(out.effects or {}) do apply(m, eff) end
  for _,ch in ipairs(out.choices or {}) do
    if m.over then break end
    if #(ch.options or {})>0 then
      local opt = M.ask(m, ch.by or 'imperial', {kind='choose', effect={text=ch.text, options=ch.options}})
      m.chosen = m.chosen or {}
      m.chosen[#m.chosen+1] = opt and opt.id
      if opt then M.absorb(m, (IAMission.choose(m.tracker, ch.ref, opt.id))) end
    end
  end
  if out.tie and not out.ending then
    -- Two endings at once: the tie-breaker's side picks; the scripted pick is the first listed.
    M.absorb(m, (IAMission.endWith(m.tracker, out.tie.endings[1])))
  end
  if out.ending and not m.over then
    m.over, m.winner, m.ending, m.endRound = true, out.ending.winner, out.ending.id, m.tracker.round or m.s.round
    for _,eff in ipairs(out.ending.effects or {}) do m.rewards[#m.rewards+1] = eff end
    for _,eff in ipairs(out.ending.rewards or {}) do m.rewards[#m.rewards+1] = eff end
  end
end

local function notify(m, fact)
  if m.over then return end
  fact.round = fact.round or m.s.round
  M.absorb(m, IAMission.notify(m.tracker, fact))
end
M.notify = notify

local function newGroupId(m, unit)
  local n, gid = 1, unit
  while m.s.groups[gid] do n = n+1; gid = unit..'-'..n end
  return gid
end

local REWARDS = {missionCard=true, forcedMission=true, credits=true, influence=true, xp=true, rewardCard=true, ally=true,
  villain=true, winCampaign=true}
-- The tracker's own state effects (counters, flags, tokens, rules, endings) need nothing on the table but these.
local TRACKER_ONLY = {setCounter=true, addCounter=true, setFlag=true, revealToken=true, flipTokens=true, removeToken=true,
  placeToken=true, trigger=true, endMission=true, revealEnding=true, choose=true, instruction=true}

apply = function(m, e)
  local s = m.s
  local k = e.kind
  local amount = m.amount
  if k=='deploy' then
    local to = e.to or {}
    local unit = e.group or e.unit
    if not unit or not T.UNITS[unit] then m.stats.unsupported.deploy = (m.stats.unsupported.deploy or 0)+1; return end
    local spec = {id=newGroupId(m, unit), unit=unit, side=e.side or 'imperial'}
    if to.point then spec.point = to.point
    elseif to.points then
      local opt = M.ask(m, to.choice or 'imperial', {kind='deployPoint', points=to.points, unit=unit})
      spec.point = opt.point
    elseif to.area then
      local squares = IAMission.squaresFor(m.mission, to, m.grid)
      local opt = M.ask(m, 'imperial', {kind='deployArea', squares=squares, unit=unit, area=to.area})
      local x, y = xy(opt.square)
      spec.at = {x, y}
    elseif to.at then local x, y = xy(to.at); spec.at = {x, y} end
    if not (spec.point or spec.at) then m.stats.refused = m.stats.refused+1; return end
    local g = T.deploy(s, spec)
    if g then
      for i,r in ipairs(m.reserve) do if r==unit then table.remove(m.reserve, i) break end end
      m.cards[spec.id] = {unit=unit, group=spec.id}; m.cardOrder[#m.cardOrder+1] = spec.id
      if e.focused then for _,fid in ipairs(g.figures) do s.figures[fid].conditions.focused = true end end
    else m.stats.refused = m.stats.refused+1 end
  elseif k=='setHealth' then
    for id,o in pairs(m.objects) do
      if (o.kind==e.target or id==e.target) and s.objects[id] then s.objects[id].unit.health = amount(e.health) end
    end
  elseif k=='openDoor' or k=='removeDoor' then
    if s.doors[e.door] then s.doors[e.door].open = true end
    if k=='removeDoor' then unlock(m, e.door) end
  elseif k=='closeDoor' then
    if s.doors[e.door] then s.doors[e.door].open = false; if e.locked then lock(m, e.door, 'all') end end
  elseif k=='openAllDoors' or k=='closeAllDoors' then
    for _,id in ipairs(doorsNamed(m, 'all')) do
      s.doors[id].open = k=='openAllDoors'
      if k=='closeAllDoors' and e.locked then lock(m, id, 'all') end
    end
  elseif k=='lockDoor' then for _,id in ipairs(doorsNamed(m, e.door)) do lock(m, id, e.to or 'all') end
  elseif k=='unlockDoor' then for _,id in ipairs(doorsNamed(m, e.door)) do unlock(m, id) end
  elseif k=='attackable' then
    local found = false
    for _,obj in ipairs(m.mission.map.objects or {}) do
      if obj.id==e.target or obj.kind==e.target then attackableObject(m, obj, e); found = true end
    end
    if not found and s.map.doors[e.target] then attackableObject(m, {id=e.target, kind='door'}, e) end
  elseif k=='activatePoint' then m.activePoints[e.point] = true
  elseif k=='deactivatePoint' then m.activePoints[e.point] = false
  elseif k=='enableRule' or k=='disableRule' then
    local rule = IAMission.rule(m.mission, e.rule)
    if rule and k=='enableRule' then M.applyRule(m, setmetatable({active=true}, {__index=rule}))
    elseif rule and rule.kind=='locked' then for _,id in ipairs(doorsNamed(m, rule.doors)) do unlock(m, id) end end
  elseif k=='threat' then
    s.threat = math.max(0, math.min(20, (s.threat or 0)+(amount(e.amount) or 0)))
  elseif k=='stopThreatGain' then s.threatLevel = 0
  elseif (k=='damage' or k=='heal' or k=='condition') and (e.figure or e.target) and s.figures[e.figure or e.target] then
    local f = s.figures[e.figure or e.target]
    if k=='damage' then T.harm(s, f, amount(e.amount) or 0, 'mission')
    elseif k=='heal' then f.damage = math.max(0, f.damage-(amount(e.amount) or 0))
    elseif T.CONDITIONS[e.condition] then f.conditions[e.condition] = true end
  elseif REWARDS[k] then
    m.rewards[#m.rewards+1] = e
  elseif not TRACKER_ONLY[k] then
    m.stats.unsupported[k] = (m.stats.unsupported[k] or 0)+1
  end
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
  if M.controls then M.controls(m, round) end
  notify(m, {on='endOfRound', round=round})
end

-- Which unit card a figure is, by its id in IATactics.UNITS.
local unitIds = nil
local function unitId(f)
  if not unitIds then
    unitIds = {}
    for id,u in pairs(T.UNITS) do unitIds[u] = id end
  end
  return unitIds[f.unit]
end
local function areaAt(m, x, y)
  if not m.areaOf then
    m.areaOf = {}
    for name,list in pairs(m.grid.areas or {}) do for _,at in ipairs(list) do m.areaOf[at] = name end end
  end
  return m.areaOf[x..','..y]
end
local function noneLeft(s, side)
  for _,id in ipairs(s.order) do local f = s.figures[id]; if f.alive and f.side==side then return false end end
  return true
end

-- Report what the last choice did, as the facts the tracker understands: doors opened, objects destroyed, heroes
-- wounded and withdrawn, figures defeated, activations, interactions and tests, deployments, figures entering areas,
-- rounds starting, and a side with nobody left.
-- The mission's standing rules, as the games master carries them out ----------------------------------------------
-- The tactics offer the actions (interact, move); the mission's rules say what they mean. This is the offline games
-- master's reading of the rule kinds that make a Rebel objective (missions/FORMAT.md):
--   interact  a figure the rule allows (by) interacting with its target (an id, a kind or a colour, or a list), when
--             carrying what it names; an attribute test (test={attributes, successes}) taken with the attribute the
--             figure rolls best; opens= doors on a pass; reveal= a token's face. Reported as interacted (and the rest).
--   carry     a token the rule lets a figure pick up: interacting with it takes it (IATactics.carry); dropped where its
--             carrier falls if dropOnDefeat. Reported as tokenTaken and tokenDropped.
--   escape    a figure the rule allows, carrying what it names, on or next to the via point (or the entrance):
--             reported as escaped.
--   control   at the end of each round, each target with a figure of the rule's side on or next to it and none of the
--             other side: reported as secured.
-- And from the endings and events: heroesAt (every hero on or next to a named target), and damaged.
local function ruleOn(m, r)
  local v = r.id and m.tracker.rules[r.id]
  if v==nil then return r.active~=false end
  return v==true
end
local function listHas(v, x)
  if type(v)=='table' then for _,y in ipairs(v) do if y==x then return true end end return false end
  return v==x
end
local function byMatches(f, by)
  if by==nil or by=='any' then return true end
  if type(by)=='table' then for _,b in ipairs(by) do if byMatches(f, b) then return true end end return false end
  if by=='rebel' or by=='imperial' then return f.side==by end
  if by=='hero' then return T.isHero(f) end
  if by=='healthy hero' then return T.isHero(f) and not f.wounded end
  return f.id==by or f.group==by
end
local function tokenMatches(target, id, kind, colour)
  return listHas(target, id) or (kind~=nil and listHas(target, kind)) or (colour~=nil and listHas(target, colour))
end
local function carrying(f, what)
  if not what then return true end
  for tid in pairs(f.carrying or {}) do if listHas(what, tid) then return true end end
  return false
end
-- The attribute a figure rolls best of those a test allows: the most surges expected from its dice.
local function bestAttribute(f, list)
  local best, bestV = nil, -1
  for _,a in ipairs(list or {}) do
    local v = 0
    for _,c in ipairs((f.unit.attributes or {})[a] or {}) do
      local faces = T.DICE[c] and T.DICE[c].faces or {}
      for _,face in ipairs(faces) do v = v+(face.surge or 0)/#faces end
    end
    if v>bestV then best, bestV = a, v end
  end
  return best or (list and list[1])
end
-- The squares of a named target: a token or point of the tactics state, a mission object or token, or a grid point.
local function squaresOf(m, target)
  local s, out = m.s, {}
  local function add(at) local x, y = xy(at); if x then out[#out+1] = {x, y} end end
  for id,t in pairs(s.tokens or {}) do
    if t.active~=false and tokenMatches(target, id, t.kind, t.colour) then out[#out+1] = {t.x, t.y} end
  end
  for _,q in ipairs(m.grid.points or {}) do
    if q.id and listHas(target, q.id) then add(q.at) end
    if target=='entrance' and q.kind=='entrance' then add(q.at) end
  end
  for _,t in ipairs(m.mission.tokens or {}) do
    if tokenMatches(target, t.id, t.kind, t.colour) then
      local at = (m.tracker.tokens[t.id] and m.tracker.tokens[t.id].at) or t.at
      if type(at)=='string' then add(at) end
    end
  end
  return out
end
M.squaresOf = squaresOf
local function near(f, squares)
  for _,sq in ipairs(squares) do
    for _,fs in ipairs(T.squaresOf(f)) do if math.max(math.abs(fs[1]-sq[1]), math.abs(fs[2]-sq[2]))<=1 then return true end end
  end
  return false
end

-- A figure interacted with a token: what the mission's rules make of it.
local function interacted(m, f, tid, kind, round)
  local s = m.s
  local token = s.tokens[tid] or {}
  local fact = {on='interacted', target=tid, kind=kind, colour=token.colour, figure=f.id, hero=T.isHero(f) and f.id or nil,
    side=f.side, round=round}
  local took = false
  for _,r in ipairs(m.mission.rules or {}) do
    if ruleOn(m, r) and byMatches(f, r.by) then
      if r.kind=='carry' and tokenMatches(r.tokens, tid, kind, token.colour) and not took then
        T.carry(s, f.id, tid)
        if s.tokens[tid] then s.tokens[tid].active = false end
        took = true
        m.carried = m.carried or {}
        m.carried[tid] = {rule=r}
        m.pendingFacts[#m.pendingFacts+1] = {on='tokenTaken', token=tid, kind=kind, colour=token.colour, figure=f.id, side=f.side, round=round}
      elseif r.kind=='interact' and tokenMatches(r.target, tid, kind, token.colour) and carrying(f, r.carrying) then
        if r.test and not fact.result then
          local attribute = bestAttribute(f, r.test.attributes)
          local ok, passed, got = pcall(T.test, s, f.id, attribute, r.test.successes or 1, m.random, tid)
          if ok then
            fact.attribute, fact.result, fact.successes = attribute, passed and 'pass' or 'fail', got
          end
        end
        if fact.result~='fail' and r.opens then
          local doors = type(r.opens)=='table' and (r.opens[tid] or r.opens) or r.opens
          for _,d in ipairs(type(doors)=='table' and doors or {doors}) do
            if s.doors[d] then s.doors[d].open = true; s.allow[d] = nil; m.pendingFacts[#m.pendingFacts+1] = {on='doorOpened', door=d, round=round} end
          end
        end
        if r.reveal then m.pendingFacts[#m.pendingFacts+1] = {on='tokenRevealed', token=tid, kind=kind, colour=token.colour, by=f.side, round=round} end
      end
    end
  end
  -- what the table has seen done: the target used (with its test passed, or untested)
  if fact.result~='fail' then m.done[tid] = true end
  notify(m, fact)
end

-- A carrier defeated or withdrawn drops what it carries, where a carry rule says so.
local function dropAll(m, f, round)
  local s = m.s
  for tid in pairs(f.carrying or {}) do
    local c = m.carried and m.carried[tid]
    if c and c.rule.dropOnDefeat then
      T.drop(s, f.id, tid)
      if s.tokens[tid] then s.tokens[tid].active = true; s.tokens[tid].x, s.tokens[tid].y = f.x, f.y end
      notify(m, {on='tokenDropped', token=tid, kind=s.tokens[tid] and s.tokens[tid].kind, figure=f.id, round=round})
    end
  end
end

-- A figure that moved: has it escaped (on or next to an escape rule's way out, carrying what it must)?
local function escapes(m, f, round)
  if m.escaped[f.id] then return end
  for _,r in ipairs(m.mission.rules or {}) do
    if r.kind=='escape' and ruleOn(m, r) and byMatches(f, r.by) and carrying(f, r.carrying) then
      if near(f, squaresOf(m, r.via or 'entrance')) then
        m.escaped[f.id] = true
        notify(m, {on='escaped', figure=f.id, group=f.group, side=f.side, round=round})
        return
      end
    end
  end
end

-- The targets endings and events name for heroesAt, gathered once.
local function heroesAtTargets(m)
  if m.atTargets then return m.atTargets end
  local out = {}
  local function walk(c)
    if type(c)~='table' then return end
    if c.any then for _,x in ipairs(c.any) do walk(x) end end
    if c.all and type(c.all)=='table' then for _,x in ipairs(c.all) do walk(x) end end
    if c.on=='heroesAt' then
      local mt = c.match or c
      out[#out+1] = {target=mt.target, kind=mt.kind, colour=mt.colour}
    end
  end
  for _,e in ipairs(m.mission.endings or {}) do walk(e.when) end
  for _,e in ipairs(m.mission.events or {}) do walk(e.when) end
  m.atTargets = out
  return out
end
local function heroesAt(m, round)
  local s = m.s
  local heroes = {}
  for _,id in ipairs(s.order) do local f = s.figures[id]; if f.alive and T.isHero(f) then heroes[#heroes+1] = f end end
  if #heroes==0 then return end
  for _,t in ipairs(heroesAtTargets(m)) do
    local squares = {}
    for tid,tk in pairs(s.tokens or {}) do
      if (t.target and listHas(t.target, tid)) or (not t.target and (t.kind==nil or tk.kind==t.kind) and (t.colour==nil or tk.colour==t.colour)) then
        squares[#squares+1] = {tk.x, tk.y}
      end
    end
    if t.target then for _,sq in ipairs(squaresOf(m, t.target)) do squares[#squares+1] = sq end end
    if #squares>0 then
      local all = true
      for _,h in ipairs(heroes) do if not near(h, squares) then all = false end end
      if all then notify(m, {on='heroesAt', target=type(t.target)=='string' and t.target or nil, kind=t.kind, colour=t.colour, round=round}) end
    end
  end
end

-- The end of the round: targets a side controls (control rules).
local function controls(m, round)
  local s = m.s
  for _,r in ipairs(m.mission.rules or {}) do
    if r.kind=='control' and ruleOn(m, r) and (r.when==nil or r.when=='endOfRound') then
      local seen = {}
      for tid,tk in pairs(s.tokens or {}) do
        if tokenMatches(r.target, tid, tk.kind, tk.colour) and not seen[tid] then
          seen[tid] = true
          local mine, theirs = false, false
          for _,id in ipairs(s.order) do
            local f = s.figures[id]
            if f.alive and near(f, {{tk.x, tk.y}}) then
              if f.side==(r.side or 'rebel') then mine = true else theirs = true end
            end
          end
          if mine and not theirs then notify(m, {on='secured', target=tid, kind=tk.kind, colour=tk.colour, side=r.side or 'rebel', round=round}) end
        end
      end
    end
  end
end
M.controls = controls

local function scan(m)
  local s = m.s
  while m.logAt<#s.log and not m.over do
    m.logAt = m.logAt+1
    local e = s.log[m.logAt]
    local ev, r = e.event, e.round
    local f = e.figure and s.figures[e.figure]
    local hero = f and T.isHero(f) and f.id or nil
    if ev=='doorOpened' then notify(m, {on='doorOpened', door=e.door, by=f and f.side, round=r})
    elseif ev=='destroyed' then notify(m, {on='destroyed', object=e.object, kind=e.kind, round=r})
    elseif ev=='wounded' then
      notify(m, {on='heroWounded', hero=e.figure, round=r})
      if not m.heroesDownSent and T.heroesDown(s) then m.heroesDownSent = true; notify(m, {on='heroesWounded', round=r}) end
    elseif ev=='damage' and f then
      notify(m, {on='damaged', figure=f.id, amount=e.amount, round=r})
      if (not f.alive) or (T.isHero(f) and f.wounded and e.amount and f.damage==0) then dropAll(m, f, r) end
    elseif ev=='withdrawn' then
      notify(m, {on='heroWithdrawn', hero=e.figure, round=r})
      if not m.heroesDownSent and T.heroesDown(s) then m.heroesDownSent = true; notify(m, {on='heroesWounded', round=r}) end
      if noneLeft(s, 'rebel') then notify(m, {on='heroesWithdrawn', round=r}) end
    elseif ev=='defeated' and f then
      notify(m, {on='defeated', figure=f.id, group=f.group, unit=unitId(f), side=f.side, round=r})
      if noneLeft(s, f.side) then notify(m, {on='allDefeated', side=f.side, round=r}) end
    elseif ev=='activated' and f then
      notify(m, {on='activationStarted', figure=f.id, group=f.group, side=f.side, hero=hero, round=r})
    elseif ev=='activationEnd' and f then
      notify(m, {on='activationEnded', figure=f.id, group=f.group, side=f.side, hero=hero, round=r})
    elseif ev=='interact' and f then
      interacted(m, f, e.token, e.kind, r)
      while #m.pendingFacts>0 and not m.over do notify(m, table.remove(m.pendingFacts, 1)) end
    elseif ev=='test' and f then
      notify(m, {on='tested', figure=f.id, hero=hero, attribute=e.attribute, result=e.passed and 'pass' or 'fail',
        target=e.subject, successes=e.successes, round=r})
    elseif ev=='deployed' and s.groups[e.group] then
      notify(m, {on='deployed', group=e.group, side=s.groups[e.group].side, round=r})
    elseif ev=='move' and f then
      escapes(m, f, r)
      if T.isHero(f) then heroesAt(m, r) end
      local x, y = T.parsePos(e.to)
      local area = x and areaAt(m, x, y)
      if area then notify(m, {on='entered', area=area, figure=f.id, side=f.side, hero=hero, round=r}) end
    elseif ev=='roundStart' then notify(m, {on='startOfRound', round=e.round})
    end
  end
end

-- A Rebel player's view: the redacted copy (IAView.rebel), with which heroes are its own and which belong to the other
-- players. Built from the state and the tracker only, never from the match's reserves, hand or Imperial secrets.
local function rebelView(m, ctrl, legal, extra)
  local opts = {legal=legal, own={}, partners={}, script=ctrl.kind~='buddy', declined={}, revealed=m.revealed,
    secret=m.secret.rebel, done=m.done}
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
  local trace = debug and debug.traceback or function(e) return e end
  local ok, out = xpcall(function()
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
  end, trace)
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
  -- A pending step that names no figure (an end-of-round card window, Heroic's token): the player of the hero its
  -- choices name.
  if not hero and s.pending then
    for _,c in ipairs(legal) do if c.figure and m.controllerOf[c.figure] then hero = c.figure break end end
    if not hero then return askRebel(m, m.rebels[1], legal) end
  end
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
    refused=m.stats.refused, unsupported=m.stats.unsupported, seed=m.seed, proposals=m.stats.proposals, declined=m.stats.declined, waits=m.stats.waits,
    byController=m.stats.byController}
end

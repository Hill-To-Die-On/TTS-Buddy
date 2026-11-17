-- Imperial Assault: the mission runner, shared by the live table (agent/play.lua) and the offline match
-- (player/match.lua). It carries out a mission written in Buddy's mission format (missions/FORMAT.md) on the tactics
-- state (IATactics): the setup, every standing rule, every effect, and every fact the tracker (IAMission) listens for.
-- Pure Lua 5.2 with no Tabletop Simulator calls. Load after the tactics, the tracker and the missions; this file is the
-- core, runner/rules.lua the rule kinds and runner/effects.lua the effects. The API is in runner/README.md.
--
-- The seam between the rules and the table: the runner owns the rules and produces presentation events (placed, moved,
-- removed, doorOpened, doorClosed, tokenMoved, tokenPlaced, tokenRemoved, tokenRevealed, tokenFlipped, sideChanged,
-- said) in r.events, which IARunner.drain hands over. The table renders them; the offline match ignores them.
--
-- Whose choice it is: a decision the runner waits on (IARunner.decision: a mission choice, where to deploy, the
-- Empire's threat plan) comes before any tactics choice; otherwise IARunner.legal lists the tactics choices less those
-- the mission's rules forbid, plus the mission's own actions.
IARunner = IARunner or {}
local R = IARunner
local T = IATactics

R.VERSION = 1
-- Every fact the runner reports to the tracker from the tactics state (and where it comes from), and every deploy
-- destination it carries out. test/ia-runner.lua checks them against missions/FORMAT.md and every Core mission.
R.REPORTS = {
  startOfRound='roundStart', endOfRound='the status phase', doorOpened='doorOpened', doorClosed='closeDoor effects',
  destroyed='destroyed', heroesWounded='wounded, withdrawn', heroesWithdrawn='withdrawn', heroWounded='wounded',
  heroWithdrawn='withdrawn', defeated='defeated', escaped='escape rules', interacted='interact, mission actions',
  tested='test', tokenRevealed='a face-down token turned up', tokenTaken='carry rules', tokenDropped='dropped',
  tokenDelivered='a carried token handed to a figure', entered='moving into an area', deployed='deployed',
  damaged='damage', secured='control rules', activationStarted='activated', activationEnded='activationEnd',
  allDefeated='defeated', doorAttacked='attacks on a door', heroesAt='heroes moving next to a target',
}
R.DEPLOY_TO = {point=true, points=true, choice=true, each=true, area=true, entrance=true, anywhere=true, near=true,
  within=true, interior=true}
R.RULES = R.RULES or {}     -- rule kind -> {apply=fn(r, rule), remove=fn(r, rule), ...} (runner/rules.lua)
R.EFFECTS = R.EFFECTS or {} -- effect kind -> fn(r, effect, ctx) (runner/effects.lua)

local function xy(at) local x, y = tostring(at):match('^(%d+),(%d+)$'); return tonumber(x), tonumber(y) end
R.xy = xy
local function key(x, y) return x..','..y end
local function listHas(v, x)
  if type(v)=='table' then for _,y in ipairs(v) do if y==x then return true end end return false end
  return v==x
end
R.listHas = listHas
function R.generator(seed)
  local x = (seed or 1) % 2147483646 + 1
  return function(n) x = (x*16807) % 2147483647; return x % n + 1 end
end

-- Presentation events, and lines said to the players --------------------------------------------------------------
local function emit(r, ev) r.events[#r.events+1] = ev; r.allEvents = r.allEvents+1 end
R.emit = emit
local function say(r, text, extra)
  if not text or text=='' then return end
  local ev = {kind='said', text=text}
  for k,v in pairs(extra or {}) do ev[k] = v end
  emit(r, ev)
end
R.say = say
function R.drain(r)
  local out = r.events
  r.events = {}
  return out
end

-- Small helpers over the tactics state ----------------------------------------------------------------------------
function R.amount(r, v, ctx) return IAMission.amount(r.tracker, v, ctx) end
function R.ruleOn(r, rule)
  local v = rule.id and r.tracker.rules[rule.id]
  if v==nil then return rule.active~=false end
  return v==true
end
function R.living(r, side)
  local out = {}
  for _,id in ipairs(r.s.order) do
    local f = r.s.figures[id]
    if f.alive and (side==nil or f.side==side) then out[#out+1] = id end
  end
  return out
end
function R.unitOf(f) return f.unit and (f.unit.id or f.unit.name) end
-- The mission figure a tactics figure is (its id in the mission's figures), or nil.
function R.named(r, fid) return r.named[fid] end
function R.figureOf(r, id)
  if r.s.figures[id] then return id end
  return r.figureOfNamed[id]
end
local function areaAt(r, x, y)
  if not r.areaOf then
    r.areaOf = {}
    for name,list in pairs(r.grid.areas or {}) do for _,at in ipairs(list) do r.areaOf[at] = name end end
  end
  return r.areaOf[key(x, y)]
end
R.areaAt = areaAt
function R.figureArea(r, f)
  for _,sq in ipairs(T.squaresOf(f)) do local a = areaAt(r, sq[1], sq[2]); if a then return a end end
  return nil
end
-- Squares of a named thing: a figure, a token of the tactics state (by id, kind or colour), an object, a door (the
-- squares beside it), a grid point or 'entrance', or a mission token.
function R.squaresOf(r, target)
  local s, out = r.s, {}
  local function add(at) local x, y = xy(at); if x then out[#out+1] = {x, y} end end
  if type(target)=='table' and target[1]==nil and target.fact then return out end
  local fid = type(target)=='string' and R.figureOf(r, target)
  if fid and s.figures[fid] and s.figures[fid].alive then return T.squaresOf(s.figures[fid]) end
  if type(target)=='string' and s.map.doors[target] then
    for k in pairs(s.map.doors[target].squares) do local x, y = T.parsePos(k); if s.map.squares[k] then out[#out+1] = {x, y} end end
    return out
  end
  if type(target)=='string' and s.objects[target] and s.objects[target].alive then return T.squaresOf(s.objects[target]) end
  for id,t in pairs(s.tokens or {}) do
    if t.active~=false and (listHas(target, id) or listHas(target, t.kind) or (t.colour~=nil and listHas(target, t.colour))) then out[#out+1] = {t.x, t.y} end
  end
  for _,q in ipairs(r.grid.points or {}) do
    if q.id and listHas(target, q.id) then add(q.at) end
    if listHas(target, 'entrance') and q.kind=='entrance' then add(q.at) end
  end
  for _,q in ipairs(r.mission.map.points or {}) do if listHas(target, q.id) then add(q.at) end end
  if #out==0 and type(target)=='string' and target:match('^%d+,%d+$') then add(target) end
  return out
end
-- Is figure f on or next to one of the squares (as the guide counts "next to": sharing an edge or a corner)?
function R.near(f, squares)
  for _,sq in ipairs(squares) do
    for _,fs in ipairs(T.squaresOf(f)) do if math.max(math.abs(fs[1]-sq[1]), math.abs(fs[2]-sq[2]))<=1 then return true end end
  end
  return false
end
-- Spaces from figure fid to a target (a figure, object or anything with squares), as the engine counts them.
function R.distanceTo(r, fid, target)
  local s = r.s
  local tid = type(target)=='string' and (R.figureOf(r, target) or target) or nil
  if tid and (s.figures[tid] or s.objects[tid]) then local ok, d = pcall(T.distance, s, fid, tid); return ok and d or nil end
  local best = nil
  for _,sq in ipairs(type(target)=='table' and target.x and {{target.x, target.y}} or R.squaresOf(r, target)) do
    local probe = '__runner-probe'
    s.objects[probe] = {id=probe, x=sq[1], y=sq[2], w=1, h=1}
    local ok, d = pcall(T.distance, s, fid, probe)
    s.objects[probe] = nil
    if ok and d and (best==nil or d<best) then best = d end
  end
  return best
end
function R.newGroupId(r, unit)
  local n, gid = 1, unit
  while r.s.groups[gid] do n = n+1; gid = unit..'-'..n end
  return gid
end

-- Decisions ---------------------------------------------------------------------------------------------------------
-- A decision: {by='rebel'|'imperial', kind=, ask={kind=, ...}, ...}. The ask is what the players' question builders
-- take (IAImperial.question, IARebel.question); the answer is the option they pick.
local function decision(r, d)
  r.decisions[#r.decisions+1] = d
  return d
end
R.queue = decision
function R.decision(r)
  if r.over then return nil end
  local d = r.decisions[1]
  if d and d.build and not d.ask then d.ask = d.build(r, d) end
  return d
end
function R.chooser(r)
  local d = R.decision(r)
  if d then return d.by end
  return T.chooser(r.s)
end

-- The options a 'choose'-shaped ask offers, each with its id (mission choices, endings, runner picks).
local function optionById(ask, id)
  local opts = (ask.effect and ask.effect.options) or ask.choices or {}
  for _,o in ipairs(opts) do if o.id==id then return o end end
  return nil
end
R.optionById = optionById

-- Facts and the tracker ---------------------------------------------------------------------------------------------
local absorb = nil
local function report(r, fact)
  if r.over then return end
  fact.round = fact.round or r.s.round
  r.facts[#r.facts+1] = fact
  absorb(r, IAMission.notify(r.tracker, fact), fact)
end
R.report = report

-- Carry out what the tracker hands back: events (said, their effects carried out), effects, endings revealed, choices
-- put to a side, a tie, and the ending.
absorb = function(r, out, fact)
  if not out then return end
  for _,ev in ipairs(out.events or {}) do
    r.revealed[#r.revealed+1] = {id=ev.id, text=ev.text}
    say(r, ev.text, {event=ev.id})
    for _,e in ipairs(ev.effects or {}) do R.apply(r, e, {fact=fact, event=ev.id}) end
  end
  for _,e in ipairs(out.effects or {}) do R.apply(r, e, {fact=fact}) end
  for _,en in ipairs(out.revealed or {}) do if en.text then say(r, 'A new way to end the mission: '..en.text) end end
  for _,c in ipairs(out.choices or {}) do
    local options = R.affordable(r, c.options or {})
    if #options==1 then
      r.chosen[#r.chosen+1] = options[1].id
      absorb(r, (IAMission.choose(r.tracker, c.ref, options[1].id)), fact)
    elseif #options>1 then
      decision(r, {by=c.by or 'imperial', kind='choose', ref=c.ref, ask={kind='choose', effect={text=c.text, options=options}}})
    end
  end
  if out.tie and not out.ending then
    local options = {}
    for _,id in ipairs(out.tie.endings) do
      for _,en in ipairs(r.mission.endings or {}) do if en.id==id then options[#options+1] = {id=id, text=en.text or id, effects={}} end end
    end
    decision(r, {by=out.tie.by or 'imperial', kind='ending', ask={kind='choose', effect={text='Two endings hold at once. Which ends the mission?', options=options}}})
  end
  if out.ending and not r.over then R.finish(r, out.ending, fact) end
end
R.absorb = absorb

-- Options a side can pay for: an option whose effects spend more threat than the Empire has is left out, unless none
-- could be paid for.
function R.affordable(r, options)
  local out = {}
  for _,o in ipairs(options) do
    local cost = 0
    for _,e in ipairs(o.effects or {}) do
      if e.kind=='threat' and (e['if']==nil or IAMission.holds(r.tracker, e['if'])) then
        local a = R.amount(r, e.amount) or 0
        if a<0 then cost = cost-a end
      end
    end
    if cost<=(r.s.threat or 0) then out[#out+1] = o end
  end
  if #out==0 then return options end
  return out
end

function R.finish(r, ending, fact)
  r.over = true
  r.winner, r.ending, r.endRound = ending.winner or 'none', ending.id, (fact and fact.round) or r.tracker.round or r.s.round
  r.decisions = {}
  say(r, ending.text, {ending=ending.id})
  for _,e in ipairs(ending.effects or {}) do r.rewards[#r.rewards+1] = e end
  for _,e in ipairs(ending.rewards or {}) do r.rewards[#r.rewards+1] = e end
end

-- Effects: R.apply carries one out on the table (runner/effects.lua has a handler for every kind). State effects are
-- the tracker's; they still change the table where the table shows them (doors, tokens, points, rules).
function R.apply(r, e, ctx)
  if r.over and not R.CAMPAIGN[e.kind] then return end
  if e['if']~=nil and not IAMission.holds(r.tracker, e['if'], ctx and ctx.fact) then return end
  local h = R.EFFECTS[e.kind]
  if not h then
    r.stats.unsupported[e.kind] = (r.stats.unsupported[e.kind] or 0)+1
    if e.text then say(r, e.text) end
    return
  end
  h(r, e, ctx or {})
end
-- Effects inside a test or a roll: their state effects go through the tracker (IAMission.applyEffects), then each is
-- carried out on the table.
function R.applyNested(r, list, ctx, where)
  if not list or #list==0 then return end
  local out = IAMission.applyEffects(r.tracker, list, where or 'nested', ctx and ctx.fact, ctx)
  local effects = out.effects or {}
  out.effects = nil
  for _,e in ipairs(effects) do R.apply(r, e, ctx) end
  absorb(r, out, ctx and ctx.fact)
end
R.CAMPAIGN = {missionCard=true, forcedMission=true, credits=true, influence=true, xp=true, rewardCard=true, ally=true,
  villain=true, winCampaign=true}

-- Standing rules ----------------------------------------------------------------------------------------------------
function R.applyRule(r, rule)
  local kind = rule.kind or ((rule.target and rule.health) and 'attackable') or nil
  local h = kind and R.RULES[kind]
  if h and h.apply then h.apply(r, rule) end
  if rule.allow then R.RULES.allow.apply(r, rule) end
  r.ruleApplied[rule.id] = true
end
function R.removeRule(r, rule)
  local kind = rule.kind or ((rule.target and rule.health) and 'attackable') or nil
  local h = kind and R.RULES[kind]
  if h and h.remove then h.remove(r, rule) end
  if rule.allow then R.RULES.allow.remove(r, rule) end
  r.ruleApplied[rule.id] = nil
end
-- Rules switched on or off by the tracker since the last look: carried out on the table, or taken back.
function R.syncRules(r)
  for _,rule in ipairs(r.mission.rules or {}) do
    local on = R.ruleOn(r, rule)
    if on and not r.ruleApplied[rule.id] then
      R.applyRule(r, rule)
      if r.started and rule.text then say(r, 'A new mission rule: '..rule.text, {rule=rule.id}) end
    elseif not on and r.ruleApplied[rule.id] then
      R.removeRule(r, rule)
      if rule.text then say(r, 'This mission rule no longer applies: '..rule.text, {rule=rule.id}) end
    end
  end
end
-- Each rule kind's hook at a moment of play (hook name -> fn(r, rule, ...)), for active rules.
function R.hook(r, name, ...)
  for _,rule in ipairs(r.mission.rules or {}) do
    if r.ruleApplied[rule.id] then
      local h = rule.kind and R.RULES[rule.kind]
      if h and h[name] then h[name](r, rule, ...) end
    end
  end
end

-- Reading the tactics log: presentation events and facts --------------------------------------------------------------
local function heroesDownCheck(r, round)
  if not r.heroesDownSent and T.heroesDown(r.s) then r.heroesDownSent = true; report(r, {on='heroesWounded', round=round}) end
end
local function noneLeft(r, side)
  for _,id in ipairs(r.s.order) do local f = r.s.figures[id]; if f.alive and f.side==side and not f.object then return false end end
  return true
end

local function figureFact(r, f, extra)
  local fact = {figure=f.id, group=f.group, unit=R.unitOf(f), side=f.side, named=r.named[f.id], hero=T.isHero(f) and f.id or nil}
  for k,v in pairs(extra or {}) do fact[k] = v end
  return fact
end
R.figureFact = figureFact

local DIGEST = {}
R.DIGEST = DIGEST
DIGEST.move = function(r, e)
  local f = r.s.figures[e.figure]
  if not f then return end
  emit(r, {kind='moved', figure=f.id, to=e.to})
  R.afterMove(r, f, e.round)
end
DIGEST.placed = function(r, e)
  local f = r.s.figures[e.figure]
  if not f then return end
  emit(r, {kind='moved', figure=f.id, to=e.to, placed=true})
  R.afterMove(r, f, e.round)
end
DIGEST.pushed = function(r, e)
  for _,id in ipairs(e.figures or {}) do
    local f = r.s.figures[type(id)=='table' and id.id or id]
    if f then emit(r, {kind='moved', figure=f.id, to=T.posKey(f.x, f.y, f.w, f.h), pushed=true}) end
  end
end
DIGEST.deployed = function(r, e)
  local g = r.s.groups[e.group]
  if not g then return end
  for _,fid in ipairs(g.figures) do
    local f = r.s.figures[fid]
    emit(r, {kind='placed', figure=fid, group=e.group, unit=R.unitOf(f), side=f.side, at=T.posKey(f.x, f.y, f.w, f.h), named=r.named[fid]})
  end
  report(r, {on='deployed', group=e.group, side=g.side, named=r.named[g.figures[1]] or r.named[e.group], round=e.round})
end
DIGEST.reinforced = function(r, e)
  local f = r.s.figures[e.figure]
  if f then emit(r, {kind='placed', figure=f.id, group=f.group, unit=R.unitOf(f), side=f.side, at=T.posKey(f.x, f.y, f.w, f.h), reinforced=true}) end
end
DIGEST.doorOpened = function(r, e)
  if r.quietDoors and r.quietDoors[e.door] then return end
  emit(r, {kind='doorOpened', door=e.door})
  local f = e.figure and r.s.figures[e.figure]
  report(r, {on='doorOpened', door=e.door, by=f and f.side, figure=e.figure, round=e.round})
end
DIGEST.destroyed = function(r, e)
  emit(r, {kind='removed', object=e.object, why='destroyed'})
  local o = r.s.objects[e.object]
  if o and o.door then R.unlockDoor(r, o.door); r.destroyedDoors[o.door] = true end
  report(r, {on='destroyed', object=e.object, kind=e.kind or (o and o.kind), by=r.lastAttacker and r.s.figures[r.lastAttacker] and r.s.figures[r.lastAttacker].side, round=e.round})
end
DIGEST.attack = function(r, e)
  r.lastAttacker = e.attacker
  local o = r.s.objects[e.target]
  local f = r.s.figures[e.attacker]
  if o and o.door and f then
    report(r, {on='doorAttacked', door=o.door, figure=f.id, side=f.side, damage=e.dealt or 0, round=e.round})
  end
  R.hook(r, 'attacked', e)
end
DIGEST.damage = function(r, e)
  local f = e.figure and r.s.figures[e.figure]
  if not f then return end
  emit(r, {kind='damaged', figure=f.id, amount=e.amount, damage=f.damage, wounded=f.wounded or nil})
  report(r, figureFact(r, f, {on='damaged', amount=e.amount, target=r.named[f.id] or R.unitOf(f), round=e.round}))
end
DIGEST.wounded = function(r, e)
  local f = r.s.figures[e.figure]
  emit(r, {kind='wounded', figure=e.figure})
  report(r, {on='heroWounded', hero=e.figure, round=e.round})
  heroesDownCheck(r, e.round)
end
DIGEST.withdrawn = function(r, e)
  local f = r.s.figures[e.figure]
  -- A mission may incapacitate a hero who would withdraw: it stays, with fewer actions (runner/rules.lua).
  if f and R.incapacitates(r, f) then return end
  emit(r, {kind='removed', figure=e.figure, why='withdrawn'})
  report(r, {on='heroWithdrawn', hero=e.figure, round=e.round})
  heroesDownCheck(r, e.round)
  if noneLeft(r, 'rebel') or R.heroesGone(r) then report(r, {on='heroesWithdrawn', round=e.round}) end
end
DIGEST.defeated = function(r, e)
  local f = r.s.figures[e.figure]
  if not f then return end
  if R.incapacitates(r, f) then return end
  emit(r, {kind='removed', figure=f.id, why='defeated'})
  report(r, figureFact(r, f, {on='defeated', round=e.round}))
  if noneLeft(r, f.side) then report(r, {on='allDefeated', side=f.side, round=e.round}) end
end
DIGEST.activated = function(r, e)
  local f = r.s.figures[e.figure]
  if not f then return end
  R.hook(r, 'activationStarted', f)
  report(r, figureFact(r, f, {on='activationStarted', round=e.round}))
end
DIGEST.activationEnd = function(r, e)
  local f = r.s.figures[e.figure]
  if not f then return end
  report(r, figureFact(r, f, {on='activationEnded', round=e.round}))
  R.hook(r, 'activationEnded', f, e)
end
DIGEST.interact = function(r, e)
  local f = r.s.figures[e.figure]
  if f then R.interacted(r, f, e.token, e.kind, e.round) end
end
DIGEST.test = function(r, e)
  local f = r.s.figures[e.figure]
  if not f then return end
  report(r, figureFact(r, f, {on='tested', attribute=e.attribute, result=e.passed and 'pass' or 'fail', target=e.subject,
    successes=e.successes, round=e.round}))
end
DIGEST.carried = function(r, e)
  emit(r, {kind='tokenMoved', token=e.token, carrier=e.figure})
end
DIGEST.dropped = function(r, e)
  local t = r.s.tokens[e.token]
  local x, y = xy(e.at)
  if t then t.active = true; if x then t.x, t.y = x, y end end
  emit(r, {kind='tokenMoved', token=e.token, at=e.at})
  report(r, {on='tokenDropped', token=e.token, kind=t and t.kind, colour=t and t.colour, figure=e.figure, round=e.round})
end
DIGEST.doorClosed = function(r, e)
  emit(r, {kind='doorClosed', door=e.door})
  R.hook(r, 'doorClosed', e.door)
  report(r, {on='doorClosed', door=e.door, round=e.round})
end
DIGEST.roundEnd = function(r, e)
  r.statusDue = r.statusDue or {}
  r.statusDue[#r.statusDue+1] = e.round
end
DIGEST.roundStart = function(r, e)
  R.hook(r, 'roundStart', e.round)
  report(r, {on='startOfRound', round=e.round})
end

-- After a figure moves or is placed: escaping, the heroes at a target, entering an area, and the rules that watch
-- figures move (doors that don't block, carriers that must stay close).
function R.afterMove(r, f, round)
  if not f.alive then return end
  R.escapes(r, f, round)
  if r.over then return end
  local area = R.figureArea(r, f)
  if area and r.lastArea[f.id]~=area then
    r.lastArea[f.id] = area
    report(r, figureFact(r, f, {on='entered', area=area, round=round}))
  elseif not area then r.lastArea[f.id] = nil end
  if r.over then return end
  R.hook(r, 'moved', f)
  if T.isHero(f) then R.heroesAt(r, round) end
end

-- Every new tactics log entry: its presentation events and its facts, in order. The status phase's own steps come once
-- the log is read (the Empire's threat plan, then the mission's end of round).
local function digest(r)
  local s = r.s
  while r.seen<#s.log and not r.over do
    r.seen = r.seen+1
    local e = s.log[r.seen]
    local h = DIGEST[e.event]
    if h then h(r, e) end
    R.syncRules(r)
  end
end
R.digest = digest

-- The status phase, as the guide orders it: after threat rises and cards are readied, the Empire deploys and
-- reinforces (a threat plan), then the mission's end of round (control, then the endOfRound fact).
local function statusPhase(r, round)
  local points = R.activePoints(r)
  decision(r, {by='imperial', kind='threat', round=round, ask={kind='threat', points=points, hand=R.hand(r),
    anywhere=r.deployAnywhere.imperial or nil}, after=function()
      if r.over then return end
      R.hook(r, 'endOfRound', round)
      report(r, {on='endOfRound', round=round})
    end})
end

-- Decisions with only one possible answer are made at once; the rules' own follow-ups run until play waits on a player.
local decideNow = nil
local function settle(r)
  for _=1,500 do
    if r.over then return end
    digest(r)
    R.syncRules(r)
    if R.syncTests then R.syncTests(r) end
    if r.over then return end
    if r.statusDue and #r.statusDue>0 and not r.decisions[1] then
      statusPhase(r, table.remove(r.statusDue, 1))
    end
    local d = R.decision(r)
    if d then
      local only = R.onlyAnswer(r, d)
      if only==nil then return end
      local ok, why = decideNow(r, only)
      if not ok then error('the runner could not settle a '..tostring(d.kind)..' decision: '..tostring(why), 0) end
    else
      R.popOrder(r)
      R.fixTurn(r)
      R.hook(r, 'idle')
      if not R.decision(r) and r.seen>=#r.s.log and not (r.statusDue and #r.statusDue>0) then return end
    end
  end
end
R.settle = settle

-- A figure defeated outside its side's activation (by an interrupt the mission gave, say) can leave the side whose turn
-- it is with nothing ready: the turn passes as the tactics would pass it, and with nobody ready on either side the round
-- ends (IATactics.nextTurn when the tactics export it; otherwise its status phase, step by step).
function R.fixTurn(r)
  local s = r.s
  if s.active or s.pending or s.stalled or s.phase~='activation' then return end
  if T.hasReady(s, s.turn) then return end
  if T.nextTurn then T.nextTurn(s) return end
  local other = T.opposite(s.turn)
  if T.hasReady(s, other) then s.turn = other return end
  local anyone = false
  for _,gid in ipairs(s.groupOrder) do
    for _,fid in ipairs(s.groups[gid].figures) do if s.figures[fid].alive then anyone = true end end
  end
  if not anyone then return end
  s.phase = 'status'
  s.log[#s.log+1] = {event='roundEnd', round=s.round}
  if s.threatLevel and s.mode~='skirmish' then s.threat = math.min(20, (s.threat or 0)+s.threatLevel) end
  for _,gid in ipairs(s.groupOrder) do s.groups[gid].used = 0 end
  for k in pairs(s.exhausted or {}) do if k:sub(1, 9)=='imperial:' then s.exhausted[k] = nil end end
  if T.openWindow and T.openWindow(s, 'endOfRound', {sides={'imperial', 'rebel'}}) then return end
  T.endOfRoundAbilities(s)
end

-- The one answer a decision allows, or nil when there is a real choice.
function R.onlyAnswer(r, d)
  local a = d.ask or {}
  if a.kind=='choose' then
    local opts = (a.effect and a.effect.options) or {}
    if #opts==1 then return {id=opts[1].id} end
    if #opts==0 then return false end
  elseif a.kind=='token' or a.kind=='openGroup' or a.kind=='target' then
    if #(a.choices or {})==1 then return {id=a.choices[1].id} end
    if #(a.choices or {})==0 then return false end
  elseif a.kind=='deployPoint' then
    if #(a.points or {})==1 then return {point=a.points[1]} end
    if #(a.points or {})==0 then return false end
  elseif a.kind=='deployArea' or a.kind=='placeHero' or a.kind=='square' then
    if #(a.squares or {})==1 then return {square=a.squares[1]} end
    if #(a.squares or {})==0 then return false end
  elseif a.kind=='threat' then
    if #(a.hand or {})==0 and not R.anyReinforce(r) then return {actions={}} end
  end
  return nil
end
function R.anyReinforce(r)
  for _,gid in ipairs(r.s.groupOrder) do
    local g = r.s.groups[gid]
    if g.side=='imperial' then
      local dead, live = false, false
      for _,fid in ipairs(g.figures) do if r.s.figures[fid].alive then live = true else dead = true end end
      if dead and live then return true end
    end
  end
  return false
end

-- Answering a decision. answer: {id=} for a choice, {point=}, {square=}, or {actions={...}} for a threat plan. false
-- (from R.onlyAnswer) drops a decision nobody can answer.
decideNow = function(r, answer)
  local d = R.decision(r)
  if not d then return false, 'no decision is waiting' end
  if answer==false then table.remove(r.decisions, 1); return true end
  if type(answer)~='table' then return false, 'no answer given' end
  local h = R.DECIDE[d.kind]
  if not h then return false, 'unknown decision '..tostring(d.kind) end
  local ok, why = h(r, d, answer)
  if ok==false then return false, why end
  for i,x in ipairs(r.decisions) do if x==d then table.remove(r.decisions, i) break end end
  if d.after then d.after(r, d, answer) end
  return true
end
function R.decide(r, answer)
  local ok, why = decideNow(r, answer)
  if not ok then return false, why end
  settle(r)
  return true
end

R.DECIDE = {}
R.DECIDE.choose = function(r, d, answer)
  local o = optionById(d.ask, answer.id)
  if not o then return false, 'no such option: '..tostring(answer.id) end
  if d.ref then
    r.chosen[#r.chosen+1] = o.id
    say(r, 'The '..(d.by=='imperial' and 'Empire' or 'Rebels')..' choose: '..(o.text or o.id))
    local out, why = IAMission.choose(r.tracker, d.ref, o.id)
    if not out then return false, why end
    absorb(r, out, d.fact)
  elseif d.pick then
    d.pick(r, o.id, o)
  end
  return true
end
R.DECIDE.target = R.DECIDE.choose
R.DECIDE.ending = function(r, d, answer)
  if not optionById(d.ask, answer.id) then return false, 'no such ending: '..tostring(answer.id) end
  local out, why = IAMission.endWith(r.tracker, answer.id)
  if not out then return false, why end
  absorb(r, out)
  return true
end
R.DECIDE.token = function(r, d, answer)
  if not optionById(d.ask, answer.id) then return false, 'no such hero: '..tostring(answer.id) end
  for _,h in ipairs(r.heroes) do if r.s.groups[h] then r.s.groups[h].activations = 1 end end
  if r.s.groups[answer.id] then r.s.groups[answer.id].activations = 2 end
  local f = r.s.figures[answer.id]
  say(r, (f and f.unit.name or answer.id)..' holds the second activation token.')
  return true
end
R.DECIDE.openGroup = function(r, d, answer)
  local o = optionById(d.ask, answer.id)
  if not o then return false, 'not an open group the Empire may take: '..tostring(answer.id) end
  local cid = R.newCardId(r, o.id)
  r.cards[cid] = {unit=o.id}
  r.cardOrder[#r.cardOrder+1] = cid
  r.secret.imperial.open = r.secret.imperial.open or {}
  r.secret.imperial.open[#r.secret.imperial.open+1] = o.id
  return true
end
function R.newCardId(r, unit)
  local n, cid = 1, unit
  while r.cards[cid] or r.s.groups[cid] do n = n+1; cid = unit..'-'..n end
  return cid
end
R.DECIDE.deployPoint = function(r, d, answer)
  if not listHas(d.ask.points, answer.point) then return false, 'not a point offered: '..tostring(answer.point) end
  d.deploy(r, {point=answer.point})
  return true
end
local function squareOk(d, sq) return listHas(d.ask.squares, sq) end
R.DECIDE.deployArea = function(r, d, answer)
  if not squareOk(d, answer.square) then return false, 'not a square offered: '..tostring(answer.square) end
  local x, y = xy(answer.square)
  d.deploy(r, {at={x, y}})
  return true
end
R.DECIDE.square = function(r, d, answer)
  if not squareOk(d, answer.square) then return false, 'not a square offered: '..tostring(answer.square) end
  d.pick(r, answer.square)
  return true
end
R.DECIDE.placeHero = function(r, d, answer)
  if not squareOk(d, answer.square) then return false, 'not a square offered: '..tostring(answer.square) end
  local f = r.s.figures[d.ask.hero]
  local x, y = xy(answer.square)
  local ok, why = T.place(r.s, f.id, x, y)
  if not ok then return false, why end
  return true
end
-- The Empire's threat plan: reinforcements and deployments it pays for. Actions it can't make are refused and counted;
-- the rest go ahead.
R.DECIDE.threat = function(r, d, answer)
  local s = r.s
  local ask = d.ask
  local deployed = 0
  for _,a in ipairs(answer.actions or {}) do
    local before = s.threat or 0
    local where = nil
    if a.at then local x, y = xy(a.at); if x then where = {x, y} end end
    local pointOk = (a.point~=nil and listHas(ask.points, a.point)) or (where~=nil and (ask.anywhere or listHas(ask.squares, a.at)))
    if not pointOk then r.stats.refused = r.stats.refused+1
    elseif a.kind=='reinforce' and ask.reinforce~=false then
      local id = T.reinforce(s, a.group, {point=a.point, at=where, pay=not ask.free})
      if not id then r.stats.refused = r.stats.refused+1 end
    elseif a.kind=='deploy' and (ask.groups==nil or deployed<ask.groups) then
      local card = r.cards[a.card]
      local inHand = false
      for _,h in ipairs(R.hand(r)) do if h.card==a.card then inHand = true end end
      if card and inHand then
        local gid = R.newGroupId(r, card.unit)
        local g = T.deploy(s, {id=gid, unit=card.unit, side='imperial', point=a.point, at=where, pay=not ask.free})
        if g then card.group = gid; deployed = deployed+1; r.groupCard[gid] = a.card
        else r.stats.refused = r.stats.refused+1 end
      else r.stats.refused = r.stats.refused+1 end
    else r.stats.refused = r.stats.refused+1 end
    r.stats.threatSpent = r.stats.threatSpent+before-(s.threat or 0)
  end
  return true
end

-- The Empire's hand: the cards of groups with no figure left on the map, and open groups not yet deployed.
function R.hand(r)
  local out = {}
  for _,cid in ipairs(r.cardOrder) do
    local card = r.cards[cid]
    local g = card.group and r.s.groups[card.group]
    local alive = false
    for _,fid in ipairs(g and g.figures or {}) do if r.s.figures[fid].alive then alive = true end end
    if not alive and not card.gone then out[#out+1] = {card=cid, unit=card.unit} end
  end
  return out
end
function R.activePoints(r)
  local out = {}
  for _,p in ipairs(r.mission.map.points or {}) do if p.kind=='deployment' and r.activePoints[p.id] then out[#out+1] = p.id end end
  for _,p in ipairs(r.extraPoints or {}) do if r.activePoints[p.id]~=false then out[#out+1] = p.id end end
  return out
end

-- Legal choices --------------------------------------------------------------------------------------------------------
function R.legal(r)
  if r.over or R.decision(r) then return {} end
  local out = {}
  local side = T.chooser(r.s)
  for _,c in ipairs(T.legal(r.s)) do if R.keep(r, c, side) then out[#out+1] = c end end
  for _,c in ipairs(R.missionChoices(r, side)) do out[#out+1] = c end
  return out
end
-- Does a mission rule forbid this tactics choice? Each rule kind may say (its keep hook).
function R.keep(r, c, side)
  for _,rule in ipairs(r.mission.rules or {}) do
    if r.ruleApplied[rule.id] then
      local h = rule.kind and R.RULES[rule.kind]
      if h and h.keep and h.keep(r, rule, c, side)==false then return false end
    end
  end
  if c.type=='interact' and side=='imperial' and r.lockedToImperial[c.target] then return false end
  return true
end
-- Actions the mission adds (a door its rules let a figure open with a test, though the door is locked).
function R.missionChoices(r, side)
  local out = {}
  for _,rule in ipairs(r.mission.rules or {}) do
    if r.ruleApplied[rule.id] then
      local h = rule.kind and R.RULES[rule.kind]
      if h and h.choices then for _,c in ipairs(h.choices(r, rule, side) or {}) do out[#out+1] = c end end
    end
  end
  return out
end

-- Making a tactics choice (or a mission action from IARunner.legal).
function R.act(r, choice)
  if r.over then return false, 'the mission is over' end
  if R.decision(r) then return false, 'a decision is waiting: '..tostring(r.decisions[1].kind) end
  if type(choice)~='table' then return false, 'no choice given' end
  local k = choice.key or T.actionKey(choice)
  local found = nil
  for _,c in ipairs(R.legal(r)) do if c.key==k then found = c break end end
  if not found then return false, 'not a legal choice now: '..tostring(k) end
  R.hook(r, 'beforeChoice', found)
  if found.type=='move' and r.s.active and r.s.active.did then r.s.active.did.moveAction = true end
  if found.mission then
    local ok, why = R.missionAction(r, found)
    if not ok then return false, why end
  else
    local ok, why = T.act(r.s, found, {random=r.random})
    if not ok then return false, why end
  end
  r.steps = r.steps+1
  R.hook(r, 'afterChoice', found)
  settle(r)
  return true
end

-- A fact the table can't read for itself, reported by the host (the Buddy window's fact command).
function R.fact(r, fact)
  if r.over then return false, 'the mission is over' end
  if type(fact)~='table' or not IAMission.FACTS[fact.on] then return false, 'not a fact the tracker knows' end
  if fact.on=='destroyed' and r.s.objects[fact.object] then
    local o = r.s.objects[fact.object]
    if o.alive then T.harm(r.s, o, o.unit.health-o.damage, 'reported') end
  elseif fact.on=='doorOpened' and r.s.doors[fact.door] and not r.s.doors[fact.door].open then
    r.s.doors[fact.door].open = true
    r.s.log[#r.s.log+1] = {event='doorOpened', door=fact.door, round=r.s.round, cause='reported'}
  else
    report(r, fact)
  end
  settle(r)
  return true
end

-- The result, as IACampaign.applyResult takes it: the campaign's effects of the ending and the mission's rewards, the
-- tracker's counters (a counted amount needs them), and what happened.
function R.result(r)
  local effects = {}
  for _,e in ipairs(r.rewards) do if R.CAMPAIGN[e.kind] then effects[#effects+1] = e end end
  local counters = {}
  for k,v in pairs(r.tracker.counters or {}) do counters[k] = v end
  local facts = {roundsPlayed=r.endRound or r.s.round, ending=r.ending}
  for i,id in ipairs(r.chosen) do facts['chosen'..i] = id end
  return {mission=r.mission.id, winner=r.winner, ending=r.ending, round=r.endRound or r.s.round, effects=effects,
    counters=counters, facts=facts, heroes=r.heroes, over=r.over}
end

-- Setting up ---------------------------------------------------------------------------------------------------------
-- IARunner.new{mission=, heroes={...}, activations=, threatLevel=, seed= or random=, heroCards={hero={card...}},
--   imperialCards={...}, attachments={[card]=unit}, partyRewards=false, open={unit...}, allowMissing=true}
function R.new(o)
  local mission = assert(o.mission, 'a mission')
  local grid = assert(IAMap.maps[mission.map.grid], mission.id..': no grid '..tostring(mission.map.grid))
  local heroes = o.heroes or {'fenn', 'gaarkhan', 'diala'}
  local r = {mission=mission, grid=grid, heroes=heroes, random=o.random or R.generator(o.seed or 1), seed=o.seed,
    events={}, allEvents=0, decisions={}, facts={}, revealed={}, rewards={}, chosen={}, seen=0, steps=0,
    objects={}, lockedToImperial={}, lockedToRebel={}, activePoints={}, reserve={}, cards={}, cardOrder={}, groupCard={},
    secret={rebel={}, imperial={}}, hidden={}, done={}, doneBy={}, named={}, figureOfNamed={}, neutral={}, escaped={},
    carried={}, lastArea={}, ruleApplied={}, deployAnywhere={}, incap={}, incapUsed={}, emulated={}, pendingFacts={},
    atReported={}, modded={}, allies={}, actsAfter={}, ordersDue={}, quietOpen={}, removedDoors={}, destroyedDoors={},
    replaced={}, controller={}, pendingMods={}, testsAdded={}, testRule={}, everCarried={},
    stats={unsupported={}, unresolved={}, refused=0, threatSpent=0}, over=false}
  for _,h in ipairs(mission.setup.requiredHeroes or {}) do
    local has = false
    for _,x in ipairs(heroes) do if x==h then has = true end end
    if not has and not o.allowMissing then error(mission.id..' needs the hero '..h, 0) end
  end
  local threatLevel = o.threatLevel or mission.setup.threatLevel
  r.threatLevel = threatLevel
  r.tracker = IAMission.new(mission, {threatLevel=threatLevel, heroes=#heroes, activations=o.activations, grid=grid})
  r.hand = function() return R.hand(r) end
  r.legalFor = function() return r.currentLegal or R.legal(r) end
  R.setup(r, o)
  IAMission.attach(r.tracker, r.s, grid)
  r.seen = #r.s.log
  R.snapshot(r)
  absorb(r, IAMission.start(r.tracker, {random=r.random}))
  R.dealt(r)
  R.syncRules(r)
  r.started = true
  settle(r)
  return r
end

-- The whole setup on the tactics state: initial groups where the mission map shows them, mission figures, heroes,
-- the party's reward cards, mission tokens, rules, points and the Empire's open groups.
function R.setup(r, o)
  local mission, grid = r.mission, r.grid
  local setup = mission.setup
  local heroes = r.heroes
  local amount = function(v) return R.amount(r, v) end
  local built = T.buildMap(grid)
  local function fits(x, y, w, h)
    for dx=0,w-1 do for dy=0,h-1 do
      local sq = built.squares[(x+dx)..','..(y+dy)]
      if not sq or sq.terrain=='blocking' or sq.terrain=='impassable' then return false end
    end end
    return true
  end
  -- Mission figures that are one figure of an initial group (Weiss on foot, the walker, the captured officer).
  local deployedByEffect = {}
  local function walk(list)
    for _,e in ipairs(list or {}) do
      if e.kind=='deploy' and e.figure then deployedByEffect[e.figure] = true end
      if e.kind=='replaceToken' and e.with then deployedByEffect[e.with] = true end
      for _,op in ipairs(e.options or {}) do walk(op.effects) end
      walk(e.pass); walk(e.fail); walk(e.effects)
    end
  end
  walk(setup.effects)
  for _,ev in ipairs(mission.events or {}) do walk(ev.effects) end
  local bindInitial = {}
  for _,mf in ipairs(mission.figures or {}) do
    if mf.unit and not mf.start and not deployedByEffect[mf.id] then
      local inInitial = false
      for _,u in ipairs(setup.initial or {}) do if u==mf.unit then inInitial = true end end
      if inInitial then bindInitial[mf.unit] = bindInitial[mf.unit] or {}; table.insert(bindInitial[mf.unit], mf) end
    end
  end
  local groups, count, nearest, neutralAt = {}, {}, {}, {}
  r.initialOrder = {}
  for _,unit in ipairs(setup.initial or {}) do
    count[unit] = (count[unit] or 0)+1
    local gid = count[unit]==1 and unit or unit..'-'..count[unit]
    local figs = {}
    local size = (T.UNITS[unit] and T.UNITS[unit].size) or {1, 1}
    local lists = IAMission.positionGroups((setup.positions or {})[unit])
    local misfit = nil
    local binds = (count[unit]==1 and bindInitial[unit]) or {}
    for i,at in ipairs(lists[count[unit]] or {}) do
      local x, y = xy(at)
      local fid = (binds[i] and binds[i].id) or (gid..'-'..i)
      if binds[i] and binds[i].side=='neutral' then
        neutralAt[#neutralAt+1] = {mf=binds[i], at=at}
      elseif fits(x, y, size[1], size[2]) then figs[#figs+1] = {id=fid, at={x, y}}
      elseif fits(x, y, size[2], size[1]) then figs[#figs+1] = {id=fid, at={x, y}, w=size[2], h=size[1]}
      else misfit = {x, y} end
    end
    if misfit then nearest[gid] = misfit; figs = {} end
    local mfSide = binds[1] and binds[1].side
    local side = (mfSide=='rebel' and 'rebel') or 'imperial'
    if #figs>0 then groups[#groups+1] = {id=gid, side=side, unit=unit, figures=figs} end
    local onlyNeutral = binds[1] and binds[1].side=='neutral' and #(lists[count[unit]] or {})<=1
    if side=='imperial' and not onlyNeutral then
      r.cards[gid] = {unit=unit, group=gid}; r.cardOrder[#r.cardOrder+1] = gid; r.groupCard[gid] = gid
    end
    if not onlyNeutral then r.initialOrder[#r.initialOrder+1] = gid end
    if side=='rebel' then r.allyGroups = r.allyGroups or {}; r.allyGroups[gid] = true end
    for _,b in ipairs(binds) do if b.side~='neutral' then r.named[b.id] = b.id; r.figureOfNamed[b.id] = b.id end end
  end
  r.s = T.new{map=grid, mode='campaign', threat=(setup.threat or 0)+(amount(setup.threatGain) or 0), threatLevel=r.threatLevel,
    round=setup.round, groups=groups, imperialCards=o.imperialCards, attachments=o.attachments}
  local s = r.s
  s.threatLevel = r.threatLevel
  for _,gid in ipairs(r.initialOrder) do
    if not s.groups[gid] and (r.cards[gid] or (r.allyGroups and r.allyGroups[gid])) then
      local unit = (r.cards[gid] and r.cards[gid].unit) or gid:gsub('%-%d+$', '')
      local side = (r.allyGroups and r.allyGroups[gid]) and 'rebel' or 'imperial'
      local pt = nil
      for _,q in ipairs(mission.map.points or {}) do if q.kind=='deployment' and q.active~=false and not pt then pt = q.id end end
      if nearest[gid] then T.deploy(s, {id=gid, unit=unit, side=side, at=nearest[gid]})
      elseif pt then T.deploy(s, {id=gid, unit=unit, side=side, point=pt}) end
    end
  end
  -- Mission figures with their own numbers: mods on their figure.
  for _,mf in ipairs(mission.figures or {}) do
    local fid = r.figureOfNamed[mf.id]
    if fid and s.figures[fid] then R.modFigure(r, s.figures[fid], mf) end
  end
  -- Heroes: on the free squares nearest the entrance (or the map's reachFrom); a named hero at its own start; 'interior'
  -- and 'anywhere' let the Rebels place each hero (a placeHero decision).
  local ex, ey = nil, nil
  for _,q in ipairs(grid.points or {}) do if q.kind=='entrance' then ex, ey = xy(q.at) end end
  if not ex and grid.reachFrom then ex, ey = xy(grid.reachFrom) end
  if not ex then
    for _,q in ipairs(mission.map.points or {}) do if q.kind=='deployment' then ex, ey = xy(q.at) end end
  end
  assert(ex, mission.id..': the grid has no entrance')
  local activations = o.activations or (#heroes==2 and 2 or 1)
  local reward = nil
  if o.partyRewards~=false then reward = (#heroes==2 and 'legendary') or (#heroes==3 and 'heroic') or nil end
  for _,h in ipairs(heroes) do
    local at = {ex, ey}
    local start = (setup.heroStarts or {})[h]
    if start then local x, y = xy(start); at = {x, y} end
    assert(T.deploy(s, {id=h, unit=h, side='rebel', at=at, figures={h}, activations=activations}))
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
  r.partyReward = reward
  -- Mission figures on the map from the start (an ally the mission gives, captives): a group of their own, or a token
  -- while they are neutral.
  for _,mf in ipairs(mission.figures or {}) do
    if mf.start and mf.at then R.placeMissionFigure(r, mf, mf.at) end
  end
  for _,n in ipairs(neutralAt) do R.placeMissionFigure(r, n.mf, n.at) end
  -- The mission's own tokens, as tactics tokens a figure may interact with. A face-down token shows neither its kind
  -- nor its colour: those stay with the runner (r.hidden) until it is revealed.
  -- A face-down token shows its back: its kind is public when every face-down token of the mission shares it (Friends
  -- of Old's mission tokens), secret when they differ (The Spice Job's decoys and keycard).
  local backs, oneBack = nil, true
  for _,t in ipairs(mission.tokens or {}) do
    if t.facedown then if backs==nil then backs = t.kind elseif backs~=t.kind then oneBack = false end end
  end
  for _,t in ipairs(mission.tokens or {}) do
    local x, y = xy(t.at)
    local here = s.tokens[t.id]
    if not here then
      s.tokens[t.id] = {id=t.id, kind=(t.facedown and not oneBack) and 'token' or (t.kind or 'token'), colour=(not t.facedown) and t.colour or nil,
        side=t.side, x=x or 0, y=y or 0, active=x~=nil and s.map.squares[key(x, y)]~=nil}
      s.tokenOrder[#s.tokenOrder+1] = t.id
    else
      -- the grid already has it as a point: the mission says what it is
      here.kind = (t.facedown and not oneBack) and 'token' or (t.kind or here.kind)
      here.colour = (not t.facedown) and (t.colour or here.colour) or nil
      here.side = t.side
    end
    if t.facedown then r.hidden[t.id] = {kind=t.kind, colour=t.colour} end
  end
  for _,q in ipairs(mission.map.points or {}) do if q.kind=='deployment' then r.activePoints[q.id] = q.active~=false end end
  for i,g in ipairs(setup.reserved or {}) do r.reserve[i] = g end
  s.turn = 'rebel'
  if not T.hasReady(s, 'rebel') then s.turn = 'imperial' end
  -- Where the heroes start, when the mission lets the Rebels place them.
  if setup.heroes=='anywhere' or setup.heroes=='interior' then
    for _,h in ipairs(heroes) do
      decision(r, {by='rebel', kind='placeHero', build=function(rr)
        return {kind='placeHero', hero=h, squares=R.emptySquares(rr, setup.heroes=='interior' and 'interior' or nil)}
      end})
    end
  end
  -- The Empire's open groups: units it may deploy later from its hand.
  if o.open then
    for _,u in ipairs(o.open) do local cid = R.newCardId(r, u); r.cards[cid] = {unit=u}; r.cardOrder[#r.cardOrder+1] = cid end
  else
    for i=1,(setup.open or 0) do
      decision(r, {by='imperial', kind='openGroup', build=function(rr)
        return {kind='openGroup', choices=R.openChoices(rr), count=setup.open, picked=i-1}
      end})
    end
  end
  -- Heroic: one hero starts with the second activation token.
  if reward=='heroic' and not o.activations then
    decision(r, {by='rebel', kind='token', build=function(rr)
      local choices = {}
      for _,h in ipairs(rr.heroes) do
        local f = rr.s.figures[h]
        choices[#choices+1] = {id=h, text='Give the second activation token to '..f.unit.name, value=T.stat(f, 'health')-f.damage}
      end
      table.sort(choices, function(a, b) if a.value~=b.value then return a.value>b.value end return a.id<b.id end)
      return {kind='token', choices=choices}
    end})
  end
  -- Optional deployment (side missions): the Empire may deploy groups from its hand now, paying their cost.
  if setup.optionalDeployment then R.optionalDeployment(r, {}) end
  local err = T.check(s)
  if err then error('setting up '..mission.id..': '..err, 0) end
end

-- Every figure and token on the map at setup, as presentation events, so the table can match what it shows.
function R.snapshot(r)
  local s = r.s
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if f.alive then emit(r, {kind='placed', figure=id, group=f.group, unit=R.unitOf(f), side=f.side, at=T.posKey(f.x, f.y, f.w, f.h), named=r.named[id], setup=true}) end
  end
  for _,tid in ipairs(s.tokenOrder) do
    local t = s.tokens[tid]
    if t.active then emit(r, {kind='tokenPlaced', token=tid, at=key(t.x, t.y), tokenKind=t.kind, colour=t.colour, setup=true}) end
  end
end

-- Units the Empire may take as open groups: its own deployment cards, not unique, not in this mission's initial or
-- reserved groups, and without a trait the mission excludes.
function R.openChoices(r)
  local setup = r.mission.setup
  local taken = {}
  for _,u in ipairs(setup.initial or {}) do taken[u] = true end
  for _,u in ipairs(setup.reserved or {}) do taken[u] = true end
  for _,c in pairs(r.cards) do taken[c.unit] = true end
  local out = {}
  for id,u in pairs(T.UNITS) do
    if u.side=='imperial' and not u.unique and not taken[id] then
      local excluded = false
      for _,tr in ipairs(u.traits or {}) do if listHas(setup.openExclude or {}, tr) then excluded = true end end
      if not excluded then out[#out+1] = {id=id, text=u.name, cost=u.cost} end
    end
  end
  table.sort(out, function(a, b) if a.cost~=b.cost then return a.cost>b.cost end return a.id<b.id end)
  return out
end

-- Empty squares a figure can stand on (in the map's interior, when asked).
function R.emptySquares(r, which)
  local s = r.s
  local occ = T.occupancy(s)
  local out = {}
  local interior = nil
  if which=='interior' then interior = {}; for _,at in ipairs(r.grid.interior or {}) do interior[at] = true end end
  for k,sq in pairs(s.map.squares) do
    if not occ[k] and sq.terrain~='blocking' and sq.terrain~='impassable' and (not interior or interior[k] or next(interior)==nil) then out[#out+1] = k end
  end
  table.sort(out, function(a, b)
    local ax, ay = xy(a); local bx, by = xy(b)
    if ay~=by then return ay<by end
    return ax<bx
  end)
  return out
end

-- A mission figure's own numbers: mods on the figure, and a unit of its own for one with stats and no card.
function R.modFigure(r, f, mf)
  if mf.mods then
    f.mods = f.mods or {}
    for k,v in pairs(mf.mods) do f.mods[k] = (f.mods[k] or 0)+(R.amount(r, v) or 0) end
  end
end
function R.missionFigure(r, id)
  for _,mf in ipairs(r.mission.figures or {}) do if mf.id==id then return mf end end
  return nil
end
-- A unit table for a mission figure that has stats and no card (the captive).
function R.unitFor(mf)
  if mf.unit then return T.UNITS[mf.unit] end
  local st = mf.stats or {}
  return {id=mf.id, name=mf.name, side=mf.side, health=st.health or 1, speed=st.speed or 4, defence=st.defence or {},
    attack={type='melee', dice={}, surges={}}, abilities={}, figures=1}
end
-- Put a mission figure on the map at a square: a group of its own (id = the mission id), or, while it is neutral, a
-- token a figure may interact with.
function R.placeMissionFigure(r, mf, at, extra)
  local s = r.s
  local x, y = xy(at)
  if mf.side=='neutral' and not (extra and extra.side) and not T.setSide then
    s.tokens[mf.id] = {id=mf.id, kind=mf.id, x=x, y=y, active=true, neutral=true}
    s.tokenOrder[#s.tokenOrder+1] = mf.id
    r.neutral[mf.id] = mf
    emit(r, {kind='tokenPlaced', token=mf.id, at=at, figure=mf.id})
    return true
  end
  local side = (extra and extra.side) or mf.side
  if side=='neutral' then r.neutral[mf.id] = mf end
  local u = R.unitFor(mf)
  local gid = s.groups[mf.id] and R.newGroupId(r, mf.id) or mf.id
  local g, why = T.deploy(s, {id=gid, unit=u, side=side, at={x, y}, figures={mf.id}})
  if not g then return false, why end
  r.named[mf.id] = mf.id; r.figureOfNamed[mf.id] = mf.id
  R.modFigure(r, s.figures[mf.id], mf)
  if side=='imperial' then r.cards[gid] = {unit=mf.unit or mf.id, group=gid, gone=mf.unit==nil}; r.cardOrder[#r.cardOrder+1] = gid; r.groupCard[gid] = gid end
  return true
end

-- Tokens dealt at setup (IAMission.start): onto spaces, under figures (carried by one of that group), or a hidden colour.
function R.dealt(r)
  local s = r.s
  for _,d in ipairs(r.mission.setup.deal or {}) do
    for _,tid in ipairs(d.tokens) do
      local tt = r.tracker.tokens[tid] or {}
      local t = s.tokens[tid]
      if t and d.spaces and tt.at then
        local x, y = xy(tt.at)
        t.x, t.y, t.active = x, y, true
        emit(r, {kind='tokenPlaced', token=tid, at=tt.at})
      elseif t and d.under and tt.holder then
        local holder = nil
        for _,gid in ipairs(s.groupOrder) do
          local g = s.groups[gid]
          if not holder and (gid==tt.holder or (s.figures[g.figures[1]] and R.unitOf(s.figures[g.figures[1]])==tt.holder)) then
            for _,fid in ipairs(g.figures) do if not holder and s.figures[fid].alive and not (s.figures[fid].carrying and next(s.figures[fid].carrying)) then holder = fid end end
          end
        end
        if holder then
          T.carry(s, holder, tid); t.active = false
          r.carried[tid] = {figure=holder}
          if d.secret then r.secret.imperial[tid] = holder end
        end
      elseif t and d.colours then
        r.hidden[tid] = r.hidden[tid] or {kind=t.kind}
        r.hidden[tid].colour = tt.colour
        t.colour = nil
      end
    end
  end
end

-- Optional deployment: the Empire may deploy groups from its hand, paying their cost (at a named point if given).
function R.optionalDeployment(r, e)
  decision(r, {by='imperial', kind='threat', build=function(rr)
    local points = e.at and {e.at} or R.activePoints(rr)
    return {kind='threat', points=points, hand=R.hand(rr), reinforce=e.reinforce or false, groups=e.groups, optional=true,
      anywhere=rr.deployAnywhere.imperial or nil}
  end})
end

-- The view the players' code reads, shaped like the offline match: r.s, r.mission, r.tracker, r.objects,
-- r.activePoints, r.lockedToImperial, r.reserve, r.secret, r.hand().
function R.matchShape(r)
  r.hand = r.hand or function() return R.hand(r) end
  return r
end

return R

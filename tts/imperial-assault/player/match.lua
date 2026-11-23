-- Imperial Assault offline: a mission played to its end with a player for each side. The mission itself is the shared
-- runner's (IARunner, tts/imperial-assault/runner): setup, standing rules, effects and the facts the tracker hears all
-- happen there, exactly as on the live table. This file seats the players, asks them, and keeps the statistics. Pure
-- Lua 5.2 with no Tabletop Simulator calls; the runner's presentation events are ignored here.
--
-- IAMatch.new{mission=, heroes={'fenn', ...}, activations=, seed=, random=, settings=, rebelSettings=, rebels=, ask=,
--   accept=, check=, threatLevel=, heroCards={hero={card, ...}}, imperialCards={...}, attachments={[card]=unitId},
--   partyRewards=false, open={unit...}, plan=, planSettings=, imperialPlan=, imperialPlanSettings=, reads=}
--   Sets the mission up through IARunner.new and answers the setup's decisions (open groups, optional deployment,
--   where heroes start, Heroic's token). rebels, if given, splits the heroes between Rebel players: {{id=,
--   kind='buddy'|'person'|'script', heroes={...}, choose=fn}, ...}. 'buddy' is the Rebel Buddy (IARebel, a teammate who
--   proposes before touching another player's hero); 'person' is a scripted stand-in for a person (IARebelBot on its
--   own heroes, saying yes to proposals unless accept=false). Left out, one scripted player plays every hero. ask(q,
--   side), if given, may answer a lettered question with a letter; nil keeps the rules-based answer.
-- IAMatch.legal(m)      -> the legal choices now (IARunner.legal: the tactics' less what the mission forbids, plus its
--   own actions).
-- IAMatch.view(m, side) -> that side's view (IAView.of).
-- IAMatch.step(m)       -> answers the runner's decision, or asks whoever must choose and makes the choice. false once
--   the mission is over.
-- IAMatch.play(m)       -> plays to the end: {winner=, ending=, rounds=, choices=, time=, slowest=, questions=, ...}
-- IAMatch.notify(m, f)  -> a fact reported as the host would (IARunner.fact).
-- Team plans (strategy phase S4, docs/strategy.md section 3): plan=true gives the Rebels a planner
--   (IARebelPlan.new(planSettings)), m.plans.rebel, whose plan each Rebel player's view carries as rv.team (the Rebel
--   Buddies steer by it; the scripted person ignores it); imperialPlan=true gives the Empire one, m.plans.imperial
--   (IAImperialPlan.new when imperial-plan.lua is loaded, strategy S5), whose plan reaches the Imperial view as
--   view.hidden.plan and steers IAImperial's groups. Each planner is fed only its
--   own side's view (IAMatch.planView) and keeps its own state and IAEval memo; m.planTimes lists the Rebel planner's
--   seconds per planning decision. Both off by default. Needs the strategy files loaded (IARebelPlan, IASituation).
-- IAMatch.planView(m, side) -> the view a side's planner reads: IAView.rebel of the side (no seat's own or partners,
--   no legal list), or IASituation.imperialView(m).
-- IAMatch.plan(m, side) -> brings that side's plan up to date (IARebelPlan.update), if it has a planner.
-- Opponent reads (strategy S6, docs/strategy.md section 5): reads=true gives each planner an opponent model
--   (IAReads.forPlanner, made for the planner's side on first use), fed IAReads.publicView(m), the public view every
--   seat may know, just before each IARebelPlan.update; the plans then use the reads (rebel-plan.lua, imperial-plan.lua).
--   reads='rebel' or 'imperial' gives the model to that side's planner only (the paired benchmark's one-side runs).
--   Each read's seconds go to the planner's readTimes, and each planning decision's read and plan together to its
--   decisionTimes. Off by default; needs reads.lua loaded.
--
-- The match is the runner itself (m.s, m.tracker, m.objects, m.activePoints, m.reserve, m.secret, m.hand()), with the
-- players and statistics added, so the players' views read it as they read the live table.
IAMatch = IAMatch or {}
local M = IAMatch
local T, E, R = IATactics, IAEval, IARunner

local function clock() return os.clock and os.clock() or 0 end

function M.new(o)
  local mission = assert(o.mission, 'a mission')
  local m = R.new{mission=mission, heroes=o.heroes or {'fenn', 'gaarkhan', 'diala'}, activations=o.activations, seed=o.seed,
    random=o.random, threatLevel=o.threatLevel, heroCards=o.heroCards, imperialCards=o.imperialCards,
    attachments=o.attachments, partyRewards=o.partyRewards, open=o.open, allowMissing=o.allowMissing}
  -- (hints=true, tests only: M.hints)
  m.settings, m.rebelSettings, m.askHook, m.check = o.settings, o.rebelSettings, o.ask, o.check
  m.accept = o.accept~=false
  assert(o.reads==nil or o.reads==true or o.reads==false or o.reads=='rebel' or o.reads=='imperial',
    'reads is true, false, \'rebel\' or \'imperial\'')
  m.reads = o.reads or false
  assert(not m.reads or (IAReads and IAReads.forPlanner), 'reads needs tts/imperial-assault/strategy/reads.lua')
  m.useHints = o.hints
  m.questions = {}
  local st = m.stats
  st.choices, st.time, st.slowest = {imperial=0, rebel=0}, {imperial=0, rebel=0}, {imperial=0, rebel=0}
  st.proposals, st.declined, st.waits, st.byController, st.decisions = 0, 0, 0, {}, 0
  m.turns = 0
  m.players = {
    imperial = function(s, tracker, view) return IAImperial.choose(s, tracker, view, m.settings) end,
    rebel = function(rv) return IARebelBot.choose(rv, m.rebelSettings) end,
  }
  m.deciders = {
    imperial = function(s, tracker, view, ask) return IAImperial.question(s, tracker, view, ask, m.settings) end,
    rebel = function(s, tracker, view, ask) return IARebelBot.question(s, tracker, view, ask) end,
  }
  m.legalFor = function() return m.currentLegal or M.legal(m) end
  -- Who plays which hero.
  m.rebels = {}
  m.controllerOf = {}
  for i,rb in ipairs(o.rebels or {{id='rebels', kind='script', heroes=m.heroes}}) do
    local ctrl = {id=rb.id or ('rebel-'..i), kind=rb.kind or 'script', heroes=rb.heroes, choose=rb.choose}
    if not ctrl.choose then
      if ctrl.kind=='buddy' then ctrl.choose = function(rv) return IARebel.choose(rv, m.rebelSettings) end
      elseif o.rebels then ctrl.choose = function(rv) return IARebelBot.choose(rv) end
      else ctrl.choose = function(rv) return m.players.rebel(rv) end end
    end
    m.rebels[i] = ctrl
    for _,h in ipairs(ctrl.heroes) do m.controllerOf[h] = ctrl end
    st.byController[ctrl.id] = {kind=ctrl.kind, heroes=ctrl.heroes, choices=0, proposals=0, accepted=0, waits=0}
  end
  m.nextController = 1
  -- One planner per side, each with its own state (none unless asked).
  m.plans = {}
  m.planTimes = {}
  if o.plan then m.plans.rebel = IARebelPlan.new(o.planSettings and assert(IARebelPlan.settings(o.planSettings)) or nil) end
  if o.imperialPlan then
    -- (S5) the Imperial plan's own adapter and templates when imperial-plan.lua is loaded; S4's bare planner otherwise
    if IAImperialPlan and IAImperialPlan.new then
      m.plans.imperial = IAImperialPlan.new(o.imperialPlanSettings and assert(IAImperialPlan.settings(o.imperialPlanSettings)) or nil)
    else
      m.plans.imperial = IARebelPlan.planner('imperial', o.imperialPlanSettings and assert(IARebelPlan.settings(o.imperialPlanSettings)) or nil)
    end
  end
  -- The setup's decisions, answered by the players.
  for _=1,100 do
    if not R.decision(m) or m.over then break end
    M.answer(m)
  end
  return m
end

function M.legal(m) return R.legal(m) end

function M.view(m, side)
  m.currentLegal = nil
  return IAView.of(m, side)
end

function M.planView(m, side)
  if side=='imperial' then return IASituation.imperialView(m) end
  return IAView.rebel(m.s, m.tracker, {revealed=m.revealed, done=m.done, doneBy=m.doneBy, hidden=m.hidden, legal={}})
end

function M.plan(m, side)
  local p = m.plans and m.plans[side]
  if not p then return nil end
  local n = #p.times
  local read = 0
  if m.reads==true or m.reads==side then
    -- the opponent model reads the public view only, before the plan is brought up to date
    local t0 = clock()
    IAReads.forPlanner(p, IAReads.publicView(m))
    read = clock()-t0
    p.readTimes = p.readTimes or {}
    p.readTimes[#p.readTimes+1] = read
  end
  local plan = IARebelPlan.update(p, M.planView(m, side))
  if #p.times>n then
    if side=='rebel' then m.planTimes[#m.planTimes+1] = p.times[#p.times] end
    p.decisionTimes = p.decisionTimes or {}
    p.decisionTimes[#p.decisionTimes+1] = read+p.times[#p.times]
  end
  return plan
end

-- A runner ask the players' question builders don't know, as a list of choices: squares (where a hero starts, where
-- a token or figure goes), sorted so the first is a sensible scripted answer.
local function adapt(m, ask, d)
  if ask.kind=='placeHero' or ask.kind=='square' or ask.kind=='deployArea' and ask.side=='rebel' then
    local cx, cy = nil, nil
    local at = m.grid.reachFrom
    for _,q in ipairs(m.grid.points or {}) do if q.kind=='entrance' then at = q.at end end
    if at then cx, cy = R.xy(at) end
    if not cx then cx, cy = math.floor((m.s.map.width or 10)/2), math.floor((m.s.map.height or 10)/2) end
    -- Where a Rebel ending's objective is (The Source's terminal): squares nearer it first, for a figure or token the
    -- Rebels move.
    local goals = {}
    if ask.kind=='square' and d.by=='rebel' then
      local function walk(c)
        if type(c)~='table' then return end
        if c.any then for _,x in ipairs(c.any) do walk(x) end return end
        local mt = c.match or {}
        for _,t in ipairs({mt.target, c.object, c.all, mt.kind}) do for _,sq in ipairs(R.squaresOf(m, t)) do goals[#goals+1] = sq end end
      end
      for _,e in ipairs(m.mission.endings or {}) do if e.winner=='rebel' then walk(e.when) end end
    end
    local function dist(x, y)
      if #goals==0 then return math.abs(x-cx)+math.abs(y-cy) end
      local best = 999
      for _,g in ipairs(goals) do best = math.min(best, math.max(math.abs(x-g[1]), math.abs(y-g[2]))) end
      return best
    end
    local squares = {}
    for i,sq in ipairs(ask.squares or {}) do squares[i] = sq end
    table.sort(squares, function(a, b)
      local ax, ay = R.xy(a); local bx, by = R.xy(b)
      local da, db = dist(ax, ay), dist(bx, by)
      if da~=db then return da<db end
      return a<b
    end)
    local choices = {}
    for i,sq in ipairs(squares) do choices[i] = {id=sq, text=sq, square=sq} end
    return {kind='choose', effect={text=ask.text or 'Where?', options=choices}}, true
  end
  if ask.kind=='openGroup' then
    local choices = {}
    for i,c in ipairs(ask.choices or {}) do choices[i] = {id=c.id, text=c.text, value=c.cost, cost=c.cost} end
    return {kind='openGroup', choices=choices}, false
  end
  return ask, false
end

-- Put a question to a side: its rules-based answer unless the hook gives a letter.
function M.ask(m, side, ask)
  local q = m.deciders[side](m.s, m.tracker, IAView.of(m, side), ask)
  local l = m.askHook and m.askHook(q, side) or nil
  local option = (side=='imperial' and IAImperial or IARebelBot).answer(q, l or q.answer)
  m.questions[#m.questions+1] = {side=side, kind=q.kind, answer=option and option.letter, default=q.answer, round=m.s.round}
  return option
end

-- Answer the runner's decision through the side that makes it.
function M.answer(m)
  local d = R.decision(m)
  if not d then return false end
  local ask, squares = adapt(m, d.ask, d)
  local option = M.ask(m, d.by, ask)
  local answer = option or {}
  if squares and option then answer = {square=option.square or option.id} end
  m.stats.decisions = m.stats.decisions+1
  local ok, why = R.decide(m, answer)
  if not ok then
    -- an answer the runner refuses: its own first answer, so the mission goes on (counted)
    m.stats.refused = m.stats.refused+1
    local a = d.ask
    local fallback = (a.effect and a.effect.options and a.effect.options[1] and {id=a.effect.options[1].id})
      or (a.choices and a.choices[1] and {id=a.choices[1].id}) or (a.points and a.points[1] and a.kind~='threat' and {point=a.points[1]})
      or (a.squares and a.squares[1] and {square=a.squares[1]}) or {actions={}}
    local ok2, why2 = R.decide(m, fallback)
    if not ok2 then error('the '..d.kind..' decision refused '..tostring(why)..' and '..tostring(why2), 0) end
  end
  return true
end

-- A fact reported as the host would report it.
function M.notify(m, fact) return R.fact(m, fact) end

-- Hints for a Rebel player in tests (hints=true): what the mission's events and hidden endings wait for that the
-- Rebels can bring about, read from data a player at the table doesn't see. Areas a Rebel figure must enter, and the
-- Imperial figures whose defeat moves the mission on. Used to check an ending can be reached; never in benchmarks.
function M.hints(m)
  local out = {}
  local function walk(c)
    if type(c)~='table' then return end
    if c.any then for _,x in ipairs(c.any) do walk(x) end return end
    if c.sameRoundAs then walk(c.sameRoundAs) end
    local mt = c.match or {}
    if c.on=='entered' and mt.area and (mt.side==nil or mt.side=='rebel') then
      local squares = {}
      for _,at in ipairs((m.grid.areas or {})[mt.area] or {}) do local x, y = R.xy(at); squares[#squares+1] = {x, y, id=mt.area} end
      out[#out+1] = {squares=squares}
    end
    if c.on=='doorOpened' and (c.door or mt.door) then
      local squares = {}
      local door = c.door or mt.door
      for _,sq in ipairs(R.squaresOf(m, door)) do squares[#squares+1] = {sq[1], sq[2], id=door} end
      -- only the figures the door lets through go to it (Sorry About the Mess: Han)
      local by = nil
      local a = m.s.allow[door]
      if type(a)=='table' and a.figures then by = {}; for fid in pairs(a.figures) do by[#by+1] = fid end end
      -- a door still locked to the Rebels (and no test opens it) is no place to wait
      local shut = a==false or (type(a)=='table' and a.rebel==false and not a.figures)
      local tested = false
      for _,t in ipairs(m.s.tests or {}) do if t.target==door then tested = true end end
      if not (m.s.doors[door] and m.s.doors[door].open) and (not shut or tested) then out[#out+1] = {squares=squares, by=by, target=door} end
    end
    if c.on=='defeated' then
      local u = mt.unit and T.UNITS[mt.unit]
      local mf = mt.named and R.missionFigure(m, mt.named)
      if (u and u.side=='imperial') or (mf and mf.side=='imperial') then out[#out+1] = {hunt=mt.unit or mt.named} end
    end
  end
  for _,e in ipairs(m.mission.events or {}) do walk(e.when) end
  for _,e in ipairs(m.mission.endings or {}) do if e.winner=='rebel' then walk(e.when) end end
  return out
end

-- A Rebel player's view: the redacted copy (IAView.rebel), with which heroes are its own and which belong to the other
-- players. Built from the state and the tracker only, never from the Empire's reserves, hand or secrets.
local function rebelView(m, ctrl, legal, extra)
  local opts = {legal=legal, own={}, partners={}, script=ctrl.kind~='buddy', declined={}, revealed=m.revealed,
    secret=m.secret.rebel, done=m.done, doneBy=m.doneBy, hidden=m.hidden, hints=m.useHints and M.hints(m) or nil,
    team=m.plans and m.plans.rebel and IARebelPlan.team(m.plans.rebel) or nil}
  for _,h in ipairs(ctrl.heroes) do opts.own[#opts.own+1] = h end
  for _,h in ipairs(m.heroes) do if m.controllerOf[h]~=ctrl then opts.partners[#opts.partners+1] = h end end
  -- allies the Rebels control are played by the first Rebel player
  if ctrl==m.rebels[1] then
    for _,id in ipairs(m.s.order) do
      local f = m.s.figures[id]
      if f.alive and f.side=='rebel' and not T.isHero(f) then opts.own[#opts.own+1] = id end
    end
  end
  for k,v in pairs(extra or {}) do opts[k] = v end
  return IAView.rebel(m.s, m.tracker, opts)
end
M.rebelView = rebelView

-- Ask one Rebel player. A proposal (the Rebel Buddy wanting to move or use another player's hero) goes to the player
-- whose hero it is: a scripted person says yes unless the match was set up with accept=false, and a no means asking
-- again with that choice declined.
local function askRebel(m, ctrl, legal, extra)
  if m.beforeRebel then m.beforeRebel(ctrl) end
  local trace = debug and debug.traceback or function(e) return e end
  local ok, out = xpcall(function()
    local view = rebelView(m, ctrl, legal, extra)
    local st = m.stats.byController[ctrl.id]
    -- the view's choices are copies (secret tokens renamed): act on the one at the same place in the real list
    local function real(ch)
      for i,x in ipairs(view.legal or {}) do if x==ch then return legal[i] end end
      return ch
    end
    for _=1,#legal+1 do
      local r = ctrl.choose(view)
      st.choices = st.choices+1
      if r and r.type=='propose' then
        m.stats.proposals = m.stats.proposals+1; st.proposals = st.proposals+1
        if m.accept then st.accepted = st.accepted+1; return real(r.choice) end
        m.stats.declined = m.stats.declined+1
        view.declined[r.choice.key] = true
      else
        return real(r)
      end
    end
    return legal[#legal]
  end, trace)
  if m.afterRebel then m.afterRebel(ctrl) end
  if not ok then error(out, 0) end
  return out
end

-- Whose Rebel choice is it? The player of the hero it concerns; for which hero activates next, each player in turn is
-- offered its own heroes, and the Rebel Buddy may wait for the other player to go first. Allies go to the first player.
function M.rebelChoice(m, legal)
  local s = m.s
  M.plan(m, 'rebel')
  if #m.rebels==1 then return askRebel(m, m.rebels[1], legal) end
  local hero = IARebel.concerns(s)
  if hero and not m.controllerOf[hero] then return askRebel(m, m.rebels[1], legal) end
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
    for _,c in ipairs(legal) do
      if c.type=='activate' and (m.controllerOf[c.figure]==ctrl or (not m.controllerOf[c.figure] and ctrl==m.rebels[1])) then own[#own+1] = c end
    end
    if #own>0 then ready[#ready+1] = {idx=idx, ctrl=ctrl, own=own} end
  end
  for i,rd in ipairs(ready) do
    local c = askRebel(m, rd.ctrl, rd.own, {mustAct=i==#ready})
    if c and c.type~='wait' then m.nextController = rd.idx%n+1; return c end
    m.stats.waits = m.stats.waits+1
    m.stats.byController[rd.ctrl.id].waits = m.stats.byController[rd.ctrl.id].waits+1
  end
  return ready[1] and ready[1].own[1] or legal[1]
end

function M.step(m)
  if m.over then return false end
  m.turns = m.turns+1
  if R.decision(m) then
    M.answer(m)
    return not m.over
  end
  local s = m.s
  local side = R.chooser(m)
  local legal = M.legal(m)
  if #legal==0 then m.over, m.stalled = true, true; return false end
  m.currentLegal = legal
  local t0 = clock()
  local c = nil
  if side=='rebel' then c = M.rebelChoice(m, legal)
  else
    M.plan(m, side)
    c = m.players[side](s, m.tracker, IAView.of(m, side))
  end
  local dt = clock()-t0
  m.currentLegal = nil
  m.stats.choices[side] = m.stats.choices[side]+1
  m.stats.time[side] = m.stats.time[side]+dt
  if dt>m.stats.slowest[side] then m.stats.slowest[side] = dt end
  local ok, why = R.act(m, c)
  if not ok then error(side..' chose '..tostring(c and c.key)..' in round '..s.round..': '..tostring(why), 0) end
  if m.check then
    local err = T.check(m.s)
    if err then error('after '..tostring(c.key)..': '..err, 0) end
  end
  return not m.over
end

function M.play(m, limit)
  limit = limit or 5000
  while M.step(m) do
    if m.steps>=limit or m.turns>=limit*3 then m.over, m.stalled = true, true break end
  end
  local s = m.s
  local terminals, heroesWounded, defeated = 0, 0, 0
  for id,o in pairs(m.objects) do if o.kind~='door' and s.objects[id] and s.objects[id].alive then terminals = terminals+1 end end
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if T.isHero(f) and (f.wounded or not f.alive) then heroesWounded = heroesWounded+1 end
    if f.side=='imperial' and not f.alive and not E.isObject(f) then defeated = defeated+1 end
  end
  local unsupported = {}
  for k,v in pairs(m.stats.unsupported) do unsupported[k] = v end
  for k,v in pairs(m.stats.unresolved) do unsupported['unresolved:'..k] = v end
  return {winner=m.winner, ending=m.ending, rounds=m.endRound or s.round, stalled=m.stalled, steps=m.steps,
    choices=m.stats.choices, time=m.stats.time, slowest=m.stats.slowest, questions=m.questions, chosen=m.chosen,
    objectsLeft=terminals, heroesWounded=heroesWounded, imperialDefeated=defeated, threatSpent=m.stats.threatSpent,
    refused=m.stats.refused, unsupported=unsupported, seed=m.seed, proposals=m.stats.proposals, declined=m.stats.declined,
    waits=m.stats.waits, byController=m.stats.byController}
end

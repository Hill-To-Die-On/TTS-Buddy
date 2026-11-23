-- Imperial Assault players: the Empire's and the Rebels' players are kept apart by construction, not by good behaviour.
-- The Rebel Buddy gets only a redacted copy (IAView.rebel), never the live tactics state or the mission tracker; any
-- read of an Imperial secret during its decisions raises; the two players share no caches; neither draws random
-- numbers; and between missions the Rebels see only the campaign's Rebel view (IAView.stage).
local MAPS = {'aftermath.lua', 'brushfire.lua', 'homecoming.lua', 'the-spice-job.lua'}
local MISSIONS = {'aftermath.lua', 'brushfire.lua', 'homecoming.lua', 'the-spice-job.lua'}
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs(MAPS) do dofile('tts/imperial-assault/maps/'..f) end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,f in ipairs(MISSIONS) do dofile('tts/imperial-assault/missions/'..f) end
for _,f in ipairs({'missions/campaign.lua', 'missions/core-campaign.lua', 'campaign/cards.lua', 'campaign/record.lua',
  'campaign/upgrades.lua', 'player/eval.lua', 'player/view.lua', 'player/imperial.lua', 'player/rebel.lua', 'runner/runner.lua', 'runner/rules.lua', 'runner/effects.lua', 'player/match.lua'}) do
  dofile('tts/imperial-assault/'..f)
end
for _,f in ipairs({'tts/strategy/core.lua', 'tts/strategy/explain.lua', 'tts/strategy/opponent.lua',
  'tts/imperial-assault/strategy/roles.lua', 'tts/imperial-assault/strategy/situation.lua',
  'tts/imperial-assault/strategy/rebel-plan.lua', 'tts/imperial-assault/strategy/imperial-plan.lua',
  'tts/imperial-assault/strategy/reads.lua'}) do dofile(f) end
local T, E, V, P, R, M = IATactics, IAEval, IAView, IAImperial, IARebel, IAMatch

local function eq(a, b, what) if a~=b then error((what or 'value')..': expected '..tostring(b)..', got '..tostring(a), 2) end end
local function yes(v, what) if not v then error((what or 'condition')..' failed', 2) end end

-- A table that raises on any read, write, length or traversal.
local function trap(name)
  local function boom() error('read an Imperial secret: '..name, 2) end
  return setmetatable({}, {__index=boom, __newindex=boom, __len=boom, __pairs=boom, __call=boom})
end
-- Every table reachable from v (not through the given shared ones), keyed by identity.
local function tablesOf(v, seen, skip)
  seen = seen or {}
  if type(v)~='table' or seen[v] or (skip and skip[v]) then return seen end
  seen[v] = true
  for k,x in pairs(v) do tablesOf(k, seen, skip); tablesOf(x, seen, skip) end
  return seen
end
-- The public, unchanging data a copy may share with the live state: the map and the unit cards.
local function sharedOK(s)
  local ok = {}
  for t in pairs(tablesOf(s.map)) do ok[t] = true end
  for _,u in pairs(T.UNITS) do for t in pairs(tablesOf(u)) do ok[t] = true end end
  for _,id in ipairs(s.order) do for t in pairs(tablesOf(s.figures[id].unit)) do ok[t] = true end end
  return ok
end

local function team(mission, seed)
  return M.new{mission=mission, heroes={'diala', 'fenn'}, seed=seed,
    rebels={{id='person', kind='person', heroes={'diala'}}, {id='buddy', kind='buddy', heroes={'fenn'}}}}
end

do -- the Rebel view is a fresh copy: nothing in it is a live table except the map and the unit cards
  local m = team(IAMissions.aftermath, 3)
  local rv = V.rebel(m.s, m.tracker, {own={'fenn'}, partners={'diala'}, revealed=m.revealed})
  yes(rv.redacted and rv.side=='rebel')
  yes(rv.state~=m.s, 'a copy of the state, not the state')
  local live = tablesOf(m.s, nil, sharedOK(m.s))
  for t in pairs(tablesOf(rv, nil, sharedOK(m.s))) do yes(not live[t], 'a table of the live state reached the Rebel view') end
  local mission = tablesOf(m.tracker)
  for t in pairs(tablesOf(rv, nil, sharedOK(m.s))) do yes(not mission[t], 'a table of the tracker reached the Rebel view') end
  -- what it holds: the board, the endings (how each side wins), the objects, the legal choices; no events, no reserves
  eq(#rv.endings, 2, 'both endings are public'); eq(#rv.goals.destroy, 4)
  eq(rv.events, nil); eq(rv.reserved, nil); eq(rv.hidden, nil); eq(rv.settings, nil)
  eq(#rv.revealed, 0, 'nothing revealed yet')
  local keysA, keysB = {}, {}
  for _,c in ipairs(rv.legal) do keysA[#keysA+1] = c.key end
  for _,c in ipairs(T.legal(m.s)) do keysB[#keysB+1] = c.key end
  eq(table.concat(keysA, ' '), table.concat(keysB, ' '), 'the copy offers exactly the live legal choices')
  -- the copy's log is empty: the Rebels play from the board, not from a history the match may annotate
  eq(#rv.state.log, 0)
end

do -- a revealed event is in the view once it fires, and only then
  local m = team(IAMissions.aftermath, 4)
  m.s.doors['atrium-door'].open = true
  M.notify(m, {on='doorOpened', door='atrium-door', round=1})
  local rv = V.rebel(m.s, m.tracker, {revealed=m.revealed})
  eq(#rv.revealed, 1, 'Fortified is revealed'); eq(rv.revealed[1].id, 'fortified')
  yes(rv.revealed[1].text and not rv.revealed[1].effects, 'its words, not its effects')
end

-- Traps for one Rebel decision: every Imperial secret the match holds raises on any read while the Rebels decide.
local function arm(m)
  local saved = {events=m.tracker.mission.events, setup=m.tracker.mission.setup, reserve=m.reserve, secret=m.secret.imperial,
    settings=m.settings, hand=m.hand, imperialMemo=E.swapMemo('imperial', trap('the Imperial player\'s memo')),
    rules=m.tracker.mission.rules}
  m.tracker.mission.events = trap('mission events'); m.tracker.mission.setup = trap('mission setup and reserves')
  m.reserve = trap('reserved groups'); m.secret.imperial = trap('agenda and class cards in hand')
  m.settings = trap('Imperial settings'); m.hand = function() error('read an Imperial secret: the hand', 2) end
  m.s.imperialPlan = trap('an Imperial plan left in the state')
  return saved
end
local function disarm(m, saved)
  m.tracker.mission.events, m.tracker.mission.setup = saved.events, saved.setup
  m.reserve, m.secret.imperial, m.settings, m.hand = saved.reserve, saved.secret, saved.settings, saved.hand
  E.swapMemo('imperial', saved.imperialMemo)
  m.s.imperialPlan = nil
end

do -- whole games with every Imperial secret trapped while the Rebel Buddy and the scripted person decide
  for _,case in ipairs({{IAMissions.aftermath, 51}, {IAMissions.aftermath, 52}, {IAMissions.brushfire, 53},
    {IAMissions.homecoming, 54}}) do
    local m = team(case[1], case[2])
    local armed
    m.beforeRebel = function() armed = arm(m) end
    m.afterRebel = function() disarm(m, armed) end
    local live = m.s
    local inner = m.rebels[2].choose
    m.rebels[2].choose = function(rv)
      yes(rv.redacted and rv.state~=live, 'the Rebel Buddy is handed the redacted copy, never the live state')
      return inner(rv)
    end
    local r = M.play(m, 3000)
    yes(r.winner or r.stalled, case[1].id..' seed '..case[2]..' plays on')
    yes(r.byController.buddy.choices>0, 'the Rebel Buddy decided')
  end
end

do -- the two players share no caches, and neither draws a random number
  local m = team(IAMissions.aftermath, 61)
  local realRandom = math.random
  local function noRandom() error('a player drew a random number', 2) end
  local function guard(fn) return function(...) math.random = noRandom; local a, b = fn(...); math.random = realRandom; return a, b end end
  m.players.imperial = guard(m.players.imperial)
  for _,ctrl in ipairs(m.rebels) do ctrl.choose = guard(ctrl.choose) end
  local ok, err = pcall(M.play, m, 3000)
  math.random = realRandom
  yes(ok, tostring(err))
  local mi, mr = E.memoOf('imperial'), E.memoOf('rebel')
  yes(mi and mr and mi~=mr, 'each player has its own memo')
  local inImperial = tablesOf(mi)
  for t in pairs(tablesOf(mr)) do yes(not inImperial[t], 'no table is in both players\' memos') end
end

do -- interleaved: each player's choices are the same whatever the other has computed, or forgotten, in between
  local function play(seed, meddle)
    local m = team(IAMissions.aftermath, seed)
    local other = team(IAMissions.aftermath, seed+1000)
    local seq = {}
    local imperial = m.players.imperial
    m.players.imperial = function(s, tracker, view)
      if meddle then
        -- the Rebel Buddy thinks about another game, then forgets everything
        local ov = V.rebel(other.s, other.tracker, {own={'fenn'}, partners={'diala'}, mustAct=true})
        if T.chooser(other.s)=='rebel' then R.choose(ov) end
        E.forget('rebel')
      end
      local c = imperial(s, tracker, view)
      seq[#seq+1] = 'I'..c.key
      return c
    end
    for _,ctrl in ipairs(m.rebels) do
      local inner = ctrl.choose
      ctrl.choose = function(rv)
        if meddle then
          -- the Empire thinks about another game, then forgets everything
          local iv = V.of(other, 'imperial'); iv.legal = M.legal(other)
          if T.chooser(other.s)=='imperial' then P.choose(other.s, other.tracker, iv) end
          E.forget('imperial')
        end
        local c = inner(rv)
        seq[#seq+1] = 'R'..tostring(c and (c.key or (c.choice and c.choice.key) or c.type))
        return c
      end
    end
    M.play(m, 400)
    return table.concat(seq, ';')
  end
  local a, b = play(71, false), play(71, true)
  yes(#a>200, 'a game long enough to tell')
  eq(b, a, 'neither player\'s choices depend on the other\'s internals')
end

do -- between missions the Rebels see only the campaign's Rebel view, whitelisted again
  local C, K, CARDS = IACampaign, IACampaigns.core, IACampaignCards.core
  local greens, sets = {}, {}
  for _,sm in ipairs(CARDS.sideMissions) do if sm.deck=='green' and #greens<4 then greens[#greens+1] = sm.mission end end
  for i,set in ipairs(CARDS.agendaSets) do if #sets<6 then sets[#sets+1] = set.id end end
  local r = assert(C.start(K, CARDS, {heroes={'gaarkhan', 'fenn'}, imperialClass='militaryMight', seed=5, green=greens, agendaSets=sets}))
  local sv = V.stage(K, CARDS, r, {own={'gaarkhan'}})
  yes(sv.redacted and sv.record and #sv.choices>0)
  eq(sv.record.imperial, nil, 'no Imperial part at all'); eq(sv.record.sideDeck, nil); eq(sv.record.rng, nil); eq(sv.record.influence, nil)
  local secret = tablesOf(r.imperial); for t in pairs(tablesOf(r.sideDeck)) do secret[t] = true end
  for t in pairs(tablesOf(sv)) do yes(not secret[t], 'no Imperial table reaches the stage view') end
  local recordTables = tablesOf(r)
  for t in pairs(tablesOf(sv)) do yes(not recordTables[t], 'the stage view is a fresh copy') end
  -- with every Imperial part of the record trapped, its choice is made from the view alone
  local saved = {r.imperial, r.sideDeck, r.rng}
  r.imperial, r.sideDeck, r.rng = trap('the Imperial record'), trap('the side mission deck'), trap('the random state')
  local c, why = R.stage(CARDS, sv)
  r.imperial, r.sideDeck, r.rng = saved[1], saved[2], saved[3]
  yes(c, 'a choice or a proposal'); yes(type(why)=='string')
  local ids = {}
  for _,ch in ipairs(sv.choices) do ids[ch.id] = true end
  yes(ids[c.id or c.choice.id], 'one of the legal stage choices')
end

-- Whole outputs, reasons and words included, for comparing two runs.
local function whole(r, why)
  if type(r)~='table' then return tostring(r)..'|'..tostring(why) end
  local c = r.choice or r
  return table.concat({tostring(r.type), tostring(c.key or c.id), tostring(r.about), tostring(r.hero), tostring(r.text),
    tostring(r.reason), tostring(why)}, '|')
end

do -- paired states: the real secrets, varied in the real structures, change nothing the Rebel Buddy says or does
  local A = IAMissions.aftermath
  local m = team(A, 81)
  local function decide()
    local hero = R.concerns(m.s)
    if hero=='diala' then return nil end
    local rv = V.rebel(m.s, m.tracker, {own={'fenn'}, partners={'diala'}, revealed=m.revealed, mustAct=true, legal=M.legal(m)})
    return whole(R.choose(rv))
  end
  local compared = 0
  for step=1,120 do
    if m.over then break end
    if T.chooser(m.s)=='rebel' then
      local a = decide()
      if a then
        -- the other world: different unrevealed events (their words, conditions and effects), other reserves, another
        -- agenda hand and class cards, other Imperial settings
        local saved = {events=A.events, reserved=A.setup.reserved, reserve=m.reserve, secret=m.secret.imperial, settings=m.settings}
        local events = {}
        for i,e in ipairs(A.events) do
          if m.tracker.fired[e.id] then events[i] = e
          else events[i] = {id=e.id, text='Something else entirely.', when={on='endOfRound', round=2},
            effects={{kind='deploy', group='atst', to={point='red'}}}} end
        end
        A.events, A.setup.reserved = events, {'atst', 'royalGuard', 'nexu'}
        m.reserve = {'atst', 'royalGuard', 'nexu'}
        m.secret.imperial = {agendaHand={'aCard', 'anotherCard'}, classCards={'somethingNasty'}, plan='go for Fenn'}
        m.settings = P.settings({guard=99, damage=1})
        local b = decide()
        A.events, A.setup.reserved = saved.events, saved.reserved
        m.reserve, m.secret.imperial, m.settings = saved.reserve, saved.secret, saved.settings
        eq(b, a, 'step '..step..': the whole output, reason and words included')
        compared = compared+1
      end
    end
    M.step(m)
  end
  yes(compared>=10, 'enough Rebel Buddy decisions compared ('..compared..')')
end

do -- the stage, on a real record: the same output whatever the Imperial side of the record holds
  local C, K, CARDS = IACampaign, IACampaigns.core, IACampaignCards.core
  local greens, sets = {}, {}
  for _,sm in ipairs(CARDS.sideMissions) do if sm.deck=='green' and #greens<4 then greens[#greens+1] = sm.mission end end
  for i,set in ipairs(CARDS.agendaSets) do if #sets<6 then sets[#sets+1] = set.id end end
  local function record(class)
    local r = assert(C.start(K, CARDS, {heroes={'gaarkhan', 'fenn'}, imperialClass=class, seed=9, green=greens, agendaSets=sets}))
    -- play the introduction and reach the Rebels' upgrade stage
    for _=1,20 do
      if r.step=='rebelUpgrade' then break end
      if r.step=='mission' then
        local ch = C.choices(K, CARDS, r)
        assert(C.choose(K, CARDS, r, ch[1]))
      elseif r.step=='playing' then
        local effects = {}
        for _,e in ipairs(IAMissions.aftermath.endings[1].effects) do effects[#effects+1] = e end
        for _,e in ipairs(IAMissions.aftermath.rewards) do effects[#effects+1] = e end
        assert(C.applyResult(K, CARDS, r, {mission=r.current.mission, winner='rebel', facts={}, crates=2, effects=effects}))
      else
        local ch = C.choices(K, CARDS, r)
        assert(C.choose(K, CARDS, r, ch[#ch]))
      end
    end
    return r
  end
  local r1, r2 = record('militaryMight'), record('technologicalSuperiority')
  eq(r1.step, 'rebelUpgrade', 'the Rebels\' upgrade stage')
  -- the second record differs on the Imperial side only: another class, its agenda deck and hand, the side deck order
  r2.heroes, r2.credits, r2.upgrade, r2.itemDecks = r1.heroes, r1.credits, r1.upgrade, r1.itemDecks
  r2.imperial.agendaHand = {'x', 'y', 'z'}; r2.imperial.xp = 7; r2.influence = 9
  local rev = {} for i=#r2.sideDeck,1,-1 do rev[#rev+1] = r2.sideDeck[i] end; r2.sideDeck = rev
  local function run(r)
    local choices = C.choices(K, CARDS, r)
    local declined, out = {}, {}
    for _=1,6 do
      local sv = V.stage(K, CARDS, r, {own={'gaarkhan'}, declined=declined, choices=choices})
      local res, why = R.stage(CARDS, sv)
      out[#out+1] = whole(res, why)
      if not res then break end
      declined[(res.choice or res).id] = true
    end
    return table.concat(out, '\n')
  end
  local a, b = run(r1), run(r2)
  yes(#a>0 and a:find('|'), 'the Rebel Buddy made stage choices')
  eq(b, a, 'the whole stage output, reasons included, is the same whatever the Empire holds')
  local sv = V.stage(K, CARDS, r1, {own={'gaarkhan'}})
  eq(sv.record.imperial, nil); eq(sv.record.influence, nil)
end

-- A plain rendering of a view's state and choices, keys sorted, for comparing two views.
local function render(v, seen)
  seen = seen or {}
  if type(v)~='table' then return tostring(v) end
  if seen[v] then return '<loop>' end
  seen[v] = true
  local ks = {}
  for k in pairs(v) do if k~='map' and k~='unit' then ks[#ks+1] = k end end
  table.sort(ks, function(a, b) return tostring(a)<tostring(b) end)
  local out = {}
  for _,k in ipairs(ks) do out[#out+1] = tostring(k)..'='..render(v[k], seen) end
  seen[v] = nil
  return '{'..table.concat(out, ',')..'}'
end

do -- the offline match's Rebel view holds no ending still hidden and no rule not switched on (as at the table)
  local m = team(IAMissions.homecoming, 4)
  local rv = M.rebelView(m, m.rebels[2], M.legal(m))
  local hiddenEnding, keptRule = nil, nil
  for _,e in ipairs(IAMissions.homecoming.endings) do if e.hidden then hiddenEnding = e.id end end
  for _,r in ipairs(IAMissions.homecoming.rules) do if m.tracker.rules[r.id]==false then keptRule = r.id end end
  yes(hiddenEnding and keptRule, 'Homecoming keeps an ending and a rule back at the start')
  for _,e in ipairs(rv.endings) do yes(e.id~=hiddenEnding, 'the hidden ending '..hiddenEnding..' is in the Rebel view') end
  for _,r in ipairs(rv.rules or {}) do yes(m.tracker.rules[r.id]~=false, 'the rule '..r.id..', not switched on, is in the Rebel view') end
  eq((rv.ruleOn or {})[keptRule], nil, 'not even its id')
end

do -- The Spice Job: which figure holds the keycard and which a decoy is the Empire's secret
  local function spice(swap)
    local m = team(IAMissions['the-spice-job'], 5)
    local holderOf = {}
    for _,id in ipairs(m.s.order) do
      for tid in pairs(m.s.figures[id].carrying or {}) do holderOf[tid] = id end
    end
    yes(holderOf.keycard and holderOf['decoy-1'], 'the keycard and a decoy are dealt under figures')
    if swap then
      local a, b = m.s.figures[holderOf.keycard], m.s.figures[holderOf['decoy-1']]
      a.carrying.keycard, b.carrying['decoy-1'] = nil, nil
      a.carrying['decoy-1'], b.carrying.keycard = true, true
    end
    return m
  end
  local m1, m2 = spice(false), spice(true)
  local v1 = M.rebelView(m1, m1.rebels[2], M.legal(m1))
  local v2 = M.rebelView(m2, m2.rebels[2], M.legal(m2))
  local text = render({v1.state, v1.legal, v1.done, v1.doneBy})
  for _,tid in ipairs({'keycard', 'decoy-1', 'decoy-2'}) do yes(not text:find(tid, 1, true), 'the token id '..tid..' is in the Rebel view') end
  eq(render({v1.state, v1.legal}), render({v2.state, v2.legal}), 'the same view whichever figure holds the keycard')
  eq(render((R.choose(v1))), render((R.choose(v2))), 'and the same choice')
end

-- Team plans (strategy S4, docs/strategy.md section 3, "Extending the separation tests" 1 to 5) ---------------------
-- One planner per side, each fed only its own side's view: m.plans.rebel (IARebelPlan, the Rebel team plan, a copy of
-- which each Rebel seat gets as rv.team) and m.plans.imperial (its plan in view.hidden.plan).
local RP = IARebelPlan
local function planned(seed)
  return M.new{mission=IAMissions.aftermath, heroes={'diala', 'fenn'}, seed=seed, plan=true, imperialPlan=true,
    rebels={{id='person', kind='person', heroes={'diala'}}, {id='buddy', kind='buddy', heroes={'fenn'}}}}
end
-- Run fn with the named fields of m.plans, memos and m.secret trapped, putting them back whatever happens.
local function trapped(m, plans, memos, secrets, fn, ...)
  local saved = {plans={}, memos={}, secrets={}}
  for _,k in ipairs(plans) do saved.plans[k] = m.plans[k]; m.plans[k] = trap('the '..k..' team plan') end
  for _,k in ipairs(memos) do saved.memos[k] = E.swapMemo(k, trap('the memo '..k)) end
  for _,k in ipairs(secrets) do saved.secrets[k] = m.secret[k]; m.secret[k] = trap('the '..k..' secret') end
  local r = {pcall(fn, ...)}
  -- (by the lists: a field that was nil goes back to nil)
  for _,k in ipairs(plans) do m.plans[k] = saved.plans[k] end
  for _,k in ipairs(memos) do E.swapMemo(k, saved.memos[k]) end
  for _,k in ipairs(secrets) do m.secret[k] = saved.secrets[k] end
  if not r[1] then error(r[2], 0) end
  return table.unpack(r, 2, 3)
end

do -- 1 and 2: each side's plan, its planner's memo and its secrets are trapped while the other side plans and decides
  local m = planned(91)
  local basePlan, imperial = M.plan, m.players.imperial
  M.plan = function(mm, side)
    if side=='imperial' then return trapped(mm, {'rebel'}, {'plan-rebel', 'rebel'}, {'rebel'}, basePlan, mm, side) end
    -- the Rebel planner, with every Imperial secret armed as for the Rebel players
    local armed = arm(mm)
    local ok, a = pcall(trapped, mm, {'imperial'}, {'plan-imperial'}, {}, basePlan, mm, side)
    disarm(mm, armed)
    if not ok then error(a, 0) end
    return a
  end
  m.players.imperial = function(...) return trapped(m, {'rebel'}, {'plan-rebel', 'rebel'}, {'rebel'}, imperial, ...) end
  local armed, savedPlan, savedMemo
  m.beforeRebel = function()
    armed = arm(m)
    savedPlan, m.plans.imperial = m.plans.imperial, trap('the Imperial team plan')
    savedMemo = E.swapMemo('plan-imperial', trap('the Imperial planner memo'))
  end
  m.afterRebel = function()
    disarm(m, armed)
    m.plans.imperial = savedPlan
    E.swapMemo('plan-imperial', savedMemo)
  end
  local ok, err = pcall(M.play, m, 3000)
  M.plan = basePlan
  yes(ok, tostring(err))
  yes(#m.plans.rebel.times>0 and #m.plans.imperial.times>0, 'both sides planned')
  yes(m.stats.byController.buddy.choices>0, 'the Rebel Buddy decided')
end

do -- 3. paired plans: hidden information of one side changes nothing in the other side's plan or choices
  local A = IAMissions.aftermath
  local m = planned(93)
  local function rebelSide()
    local p = RP.new()
    RP.update(p, M.planView(m, 'rebel'))
    local team = RP.team(p)
    local hero = R.concerns(m.s)
    local choice = ''
    if hero~='diala' then
      local legal = M.legal(m)
      local rv = IAView.rebel(m.s, m.tracker, {own={'fenn'}, partners={'diala'}, revealed=m.revealed, mustAct=true, legal=legal,
        done=m.done, doneBy=m.doneBy, team=team})
      choice = whole(R.choose(rv))
    end
    return render(team)..'#'..choice
  end
  local function imperialSide()
    local p = IAImperialPlan.new()
    RP.update(p, M.planView(m, 'imperial'))
    local view = IAView.of(m, 'imperial'); view.legal = M.legal(m)
    local c = P.choose(m.s, m.tracker, view, m.settings)
    return render(RP.team(p))..'#'..tostring(c and c.key)
  end
  local rebelCompared, imperialCompared = 0, 0
  for step=1,160 do
    if m.over then break end
    local side = T.chooser(m.s)
    if side=='rebel' and rebelCompared<8 then
      local a = rebelSide()
      -- the other world: other unrevealed events, reserves, hand, agenda and settings, and another Imperial plan
      local saved = {events=A.events, reserved=A.setup.reserved, reserve=m.reserve, secret=m.secret.imperial, settings=m.settings,
        plan=m.plans.imperial}
      local events = {}
      for i,e in ipairs(A.events) do
        if m.tracker.fired[e.id] then events[i] = e
        else events[i] = {id=e.id, text='Something else entirely.', when={on='endOfRound', round=2},
          effects={{kind='deploy', group='atst', to={point='red'}}}} end
      end
      A.events, A.setup.reserved, m.reserve = events, {'atst', 'royalGuard', 'nexu'}, {'atst', 'royalGuard', 'nexu'}
      m.secret.imperial = {agendaHand={'aCard'}, classCards={'somethingNasty'}}
      m.settings = P.settings({guard=99, damage=1})
      m.plans.imperial = {side='imperial', plan={id='other', tasks={}, assign={}, steps={}}, times={}}
      local b = rebelSide()
      A.events, A.setup.reserved, m.reserve, m.secret.imperial, m.settings, m.plans.imperial =
        saved.events, saved.reserved, saved.reserve, saved.secret, saved.settings, saved.plan
      eq(b, a, 'step '..step..': the same Rebel plan and choice whatever the Empire hides')
      rebelCompared = rebelCompared+1
    elseif side=='imperial' and imperialCompared<8 then
      local a = imperialSide()
      -- the other world: another Rebel team plan and another Rebel secret
      local saved = {plan=m.plans.rebel, secret=m.secret.rebel}
      m.plans.rebel = {side='rebel', plan={id='rush:somewhere', tasks={{piece='fenn', task='work', target='destroy:terminal-1'}},
        assign={fenn={task='work', target='destroy:terminal-1'}}, steps={'destroy:terminal-1'}}, times={}}
      m.secret.rebel = {plan='go round the back'}
      local b = imperialSide()
      m.plans.rebel, m.secret.rebel = saved.plan, saved.secret
      eq(b, a, 'step '..step..': the same Imperial plan and choice whatever the Rebels plan')
      imperialCompared = imperialCompared+1
    end
    M.step(m)
  end
  yes(rebelCompared>=5 and imperialCompared>=5, 'enough decisions compared ('..rebelCompared..', '..imperialCompared..')')
end

do -- 4 and 5: no table of either plan is reachable from the other side's view, and the planners share no table
  local m = planned(95)
  local checks = 0
  for step=1,400 do
    if m.over then break end
    M.step(m)
    if step%25==0 and m.plans.rebel.plan and m.plans.imperial.plan then
      local shared = sharedOK(m.s)
      local rebelPlan, imperialPlan = tablesOf(m.plans.rebel, nil, shared), tablesOf(m.plans.imperial, nil, shared)
      -- 4. what the Empire sees (its player's view and its planner's view) reaches nothing of the Rebel plan
      local iv = IAView.of(m, 'imperial')
      yes(iv.hidden.plan, 'the Imperial plan reaches the Imperial view')
      for t in pairs(tablesOf({iv, M.planView(m, 'imperial')}, nil, shared)) do yes(not rebelPlan[t], 'a Rebel plan table is reachable from an Imperial view') end
      eq(render(iv):find('team=', 1, true), nil, 'no Rebel team copy in the Imperial view')
      -- and the reverse: every Rebel seat's view reaches nothing of the Imperial plan
      for _,ctrl in ipairs(m.rebels) do
        local rv = M.rebelView(m, ctrl, M.legal(m))
        yes(rv.team, 'each Rebel seat gets the team plan')
        eq(rv.hidden, nil)
        for t in pairs(tablesOf({rv, M.planView(m, 'rebel')}, nil, shared)) do yes(not imperialPlan[t], 'an Imperial plan table is reachable from a Rebel view') end
      end
      -- 5. the two planners share no table (beyond the map and the unit cards)
      for t in pairs(rebelPlan) do yes(not imperialPlan[t], 'the two planners share a table') end
      checks = checks+1
    end
  end
  yes(checks>=2, 'checked during play ('..checks..')')
  -- 5. each planner's IAEval memo is its own, keyed by side like IAEval.use
  local mr, mi = E.memoOf('plan-rebel'), E.memoOf('plan-imperial')
  yes(mr and mi and mr~=mi, 'each planner has its own memo')
  local inImperial = tablesOf(mi)
  for t in pairs(tablesOf(mr)) do yes(not inImperial[t], 'no table is in both planners\' memos') end
  for _,who in ipairs({'rebel', 'imperial'}) do yes(E.memoOf(who)~=mr and E.memoOf(who)~=mi, 'the planners\' memos are not the players\'') end
end

-- The Imperial plan steers the Empire (strategy S5) ------------------------------------------------------------------
-- Now that the Imperial plan changes what the Empire does, it is checked again on both sides: it never reaches a Rebel
-- seat's view or rv.team, and the Imperial planner reads only IASituation.imperialView. Each check is also run on a
-- deliberate leak, to show it would catch one.
local IPLAN = IAImperialPlan
local MARK = 'S5-IMPERIAL-PLAN-MARKER'
local function bothPlanned(seed)
  return M.new{mission=IAMissions.aftermath, heroes={'diala', 'fenn'}, seed=seed, plan=true, imperialPlan=true,
    rebels={{id='diala-seat', kind='buddy', heroes={'diala'}}, {id='fenn-seat', kind='buddy', heroes={'fenn'}}}}
end
-- Why a Rebel seat's view leaks the Imperial plan, or nil: the marker planted in it, or one of its tables.
local function rebelLeak(m)
  local shared = sharedOK(m.s)
  local planTables = tablesOf(m.plans.imperial, nil, shared)
  for t in pairs(tablesOf(IAView.of(m, 'imperial').hidden.plan, nil, shared)) do planTables[t] = true end
  for _,ctrl in ipairs(m.rebels) do
    local rv = M.rebelView(m, ctrl, M.legal(m))
    if render(rv):find(MARK, 1, true) then return 'the marker is in '..ctrl.id..'\'s view' end
    if render(rv.team or {}):find(MARK, 1, true) then return 'the marker is in '..ctrl.id..'\'s rv.team' end
    for t in pairs(tablesOf(rv, nil, shared)) do if planTables[t] then return 'an Imperial plan table in '..ctrl.id..'\'s view' end end
  end
  return nil
end

do -- the Rebel views and rv.team never carry the Imperial plan, during play with both sides planning
  local m = bothPlanned(97)
  local p = m.plans.imperial
  -- plant the marker in every Imperial plan as it is made: its name, its explanation and its copy's focus reason
  local baseUpdate = RP.update
  RP.update = function(planner, view)
    local plan, changed = baseUpdate(planner, view)
    if planner==p and planner.plan then
      planner.plan.name = MARK..' '..tostring(planner.plan.name)
      planner.plan.why = planner.plan.why or {}
      planner.plan.why.marker = MARK
      if planner.obj and planner.obj['hunt:runner'] then planner.obj['hunt:runner'].runnerWhy = MARK end
    end
    return plan, changed
  end
  local checks, seenMark = 0, false
  local ok, err = pcall(function()
    for step=1,300 do
      if m.over then break end
      M.step(m)
      if step%25==0 and p.plan then
        local iv = IAView.of(m, 'imperial')
        if render(iv.hidden.plan):find(MARK, 1, true) then seenMark = true end
        local why = rebelLeak(m)
        if why then error(why, 0) end
        checks = checks+1
      end
    end
  end)
  -- a deliberate leak: a Rebel view that carries the Imperial plan's copy is caught
  local caught = nil
  if ok then
    local baseView = M.rebelView
    M.rebelView = function(mm, ctrl, legal, extra)
      local rv = baseView(mm, ctrl, legal, extra)
      rv.team = rv.team or {}
      rv.team.leak = IAView.of(mm, 'imperial').hidden.plan
      return rv
    end
    caught = rebelLeak(m)
    M.rebelView = baseView
  end
  RP.update = baseUpdate
  yes(ok, tostring(err))
  yes(seenMark, 'the marker reached the Imperial view, where it belongs')
  yes(checks>=3, 'checked during play ('..checks..')')
  yes(caught, 'a deliberate leak into rv.team is caught')
  yes(#p.times>0, 'the Empire planned')
end

do -- the Imperial planner reads only IASituation.imperialView
  local m = bothPlanned(98)
  for _=1,60 do if m.over then break end M.step(m) end
  local shared = sharedOK(m.s)
  local iv = M.planView(m, 'imperial')
  -- nothing in its view is a table of the live state, the tracker, the Rebel plan or the Rebels' secret
  local live = tablesOf({m.s, m.tracker, m.plans.rebel, m.secret.rebel}, nil, shared)
  for t in pairs(tablesOf(iv, nil, shared)) do yes(not live[t], 'a live table reached the Imperial planner\'s view') end
  -- and with the whole match trapped, the planner plans from that view alone
  local FIELDS = {'s', 'tracker', 'plans', 'secret', 'reserve', 'hand', 'objects', 'done', 'doneBy', 'revealed', 'hidden',
    'mission', 'activePoints', 'grid'}
  local function trapMatch()
    local saved = {}
    for _,k in ipairs(FIELDS) do saved[k] = m[k]; m[k] = trap('the match\'s '..k) end
    return saved
  end
  local function untrap(saved) for _,k in ipairs(FIELDS) do m[k] = saved[k] end end
  local saved = trapMatch()
  local ok, err = pcall(function()
    local p = IPLAN.new()
    RP.update(p, iv)
    return IPLAN.team(p)
  end)
  untrap(saved)
  yes(ok, tostring(err))
  -- a deliberate leak is caught: a view carrying the live state reads the trapped match
  local leaky = M.planView(m, 'imperial')
  saved = trapMatch()
  leaky.state = m.s
  local ok2 = pcall(function() RP.update(IPLAN.new(), leaky) end)
  untrap(saved)
  yes(not ok2, 'a planner handed the live state is caught')
end

-- Opponent models (strategy S6, docs/strategy.md section 3, "Extending the separation tests" 6 and 7) -----------------
-- Each seat's opponent model (StrategyOpponent, with IAReads for the game) is built from the public view alone:
-- IAReads.publicView(m), or a Rebel seat's own view stripped to its public part. Test 7's other half, the memory files
-- per side, is on the Node side: test/tendencies.test.js.
local OM, RD = StrategyOpponent, IAReads
local function modelText(model) return render({reads=model.reads, history=model.history, facts=model.facts}) end

do -- 6a. a whole game with every secret of both sides trapped while both opponent models read
  local m = planned(97)
  local models = {imperial=RD.model('imperial'), rebel=RD.model('rebel')}
  local reads = 0
  for step=1,150 do
    if m.over then break end
    if step%3==1 then
      local armed = arm(m)
      local ok, err = pcall(trapped, m, {'rebel', 'imperial'}, {'plan-rebel', 'plan-imperial', 'rebel'}, {'rebel'}, function()
        for _,side in ipairs({'imperial', 'rebel'}) do assert(RD.update(models[side], RD.publicView(m))) end
      end)
      disarm(m, armed)
      yes(ok, tostring(err))
      reads = reads+1
    end
    M.step(m)
  end
  yes(reads>=20, 'enough reads during play ('..reads..')')
  yes(#models.imperial.history>0 and #models.rebel.history>0, 'both models kept their history')
end

do -- 6b. paired matches: hidden information of either side changes nothing in either opponent model
  local A = IAMissions.aftermath
  local m = planned(98)
  local real = {imperial=RD.model('imperial'), rebel=RD.model('rebel')}
  local other = {imperial=RD.model('imperial'), rebel=RD.model('rebel')}
  local compared = 0
  for step=1,120 do
    if m.over then break end
    if step%4==1 then
      for _,side in ipairs({'imperial', 'rebel'}) do RD.update(real[side], RD.publicView(m)) end
      -- the other world: other unrevealed events, reserves, hand, agenda, settings and plans of both sides
      local saved = {events=A.events, reserved=A.setup.reserved, reserve=m.reserve, isecret=m.secret.imperial,
        rsecret=m.secret.rebel, settings=m.settings, iplan=m.plans.imperial, rplan=m.plans.rebel}
      local events = {}
      for i,e in ipairs(A.events) do
        if m.tracker.fired[e.id] then events[i] = e
        else events[i] = {id=e.id, text='Something else entirely.', when={on='endOfRound', round=2},
          effects={{kind='deploy', group='atst', to={point='red'}}}} end
      end
      A.events, A.setup.reserved, m.reserve = events, {'atst', 'royalGuard', 'nexu'}, {'atst', 'royalGuard', 'nexu'}
      m.secret.imperial, m.secret.rebel = {agendaHand={'aCard'}, classCards={'somethingNasty'}}, {plan='go round the back'}
      m.settings = P.settings({guard=99, damage=1})
      m.plans.imperial = {side='imperial', plan={id='other', tasks={}, assign={}, steps={}}, times={}}
      m.plans.rebel = {side='rebel', plan={id='rush:somewhere', tasks={}, assign={}, steps={}}, times={}}
      for _,side in ipairs({'imperial', 'rebel'}) do RD.update(other[side], RD.publicView(m)) end
      A.events, A.setup.reserved, m.reserve, m.secret.imperial, m.secret.rebel, m.settings, m.plans.imperial, m.plans.rebel =
        saved.events, saved.reserved, saved.reserve, saved.isecret, saved.rsecret, saved.settings, saved.iplan, saved.rplan
      for _,side in ipairs({'imperial', 'rebel'}) do
        eq(modelText(other[side]), modelText(real[side]), 'step '..step..': the '..side..' opponent model whatever is hidden')
      end
      compared = compared+1
    end
    M.step(m)
  end
  yes(compared>=15, 'enough steps compared ('..compared..')')
  -- and a Rebel seat's own view, team plan and secret included, gives the model the public view gives
  local seat, pub = RD.model('rebel'), RD.model('rebel')
  RD.update(seat, M.rebelView(m, m.rebels[2], M.legal(m)))
  RD.update(pub, RD.publicView(m))
  eq(modelText(seat), modelText(pub), 'a seat\'s own secrets and plan stay out of its opponent model')
  -- an Imperial view, which holds the games master's secrets, is refused outright
  eq((RD.update(RD.model('imperial'), IAView.of(m, 'imperial'))), nil, 'an Imperial view is not read')
  eq((RD.update(RD.model('imperial'), IASituation.imperialView(m))), nil, 'nor the Imperial planner\'s view')
end

do -- 6c. The Spice Job: which figure holds the keycard changes neither side's opponent model
  local function spiceMatch(swap)
    local m = team(IAMissions['the-spice-job'], 5)
    if swap then
      local holderOf = {}
      for _,id in ipairs(m.s.order) do for tid in pairs(m.s.figures[id].carrying or {}) do holderOf[tid] = id end end
      local a, b = m.s.figures[holderOf.keycard], m.s.figures[holderOf['decoy-1']]
      a.carrying.keycard, b.carrying['decoy-1'] = nil, nil
      a.carrying['decoy-1'], b.carrying.keycard = true, true
    end
    return m
  end
  local m1, m2 = spiceMatch(false), spiceMatch(true)
  for _,side in ipairs({'imperial', 'rebel'}) do
    local a, b = RD.model(side), RD.model(side)
    RD.update(a, RD.publicView(m1)); RD.update(b, RD.publicView(m2))
    eq(modelText(a), modelText(b), 'the '..side..' model, whichever figure holds the keycard')
    for _,tid in ipairs({'keycard', 'decoy-1', 'decoy-2'}) do
      yes(not modelText(a):find(tid, 1, true), 'the token id '..tid..' is in the '..side..' opponent model')
    end
  end
end

do -- 7 (the Lua half). A seat takes only its own side's tendencies; the two sides' models share no table
  local m = planned(99)
  local ri, rr = RD.model('imperial'), RD.model('rebel')
  local function digest(side) return {schema=1, game='imperial-assault', side=side, tendencies={objective={lean=1, seen=9, bound=0.2}}} end
  yes(not OM.tendencies(rr, digest('imperial')), 'a Rebel seat cannot load the Empire\'s tendencies')
  yes(not OM.tendencies(ri, digest('rebel')), 'nor the Empire the Rebels\'')
  yes(OM.tendencies(rr, digest('rebel')) and OM.tendencies(ri, digest('imperial')), 'each loads its own')
  for _=1,30 do M.step(m) end
  RD.update(ri, RD.publicView(m)); RD.update(rr, RD.publicView(m))
  local shared = sharedOK(m.s)
  local inImperial = tablesOf(ri, nil, shared)
  for t in pairs(tablesOf(rr, nil, shared)) do yes(not inImperial[t], 'the two sides\' opponent models share a table') end
  local mr, mi = E.memoOf('reads-rebel'), E.memoOf('reads-imperial')
  yes(mr and mi and mr~=mi, 'each reader has its own IAEval memo')
  for _,who in ipairs({'rebel', 'imperial', 'plan-rebel', 'plan-imperial'}) do
    yes(E.memoOf(who)~=mr and E.memoOf(who)~=mi, 'the readers\' memos are not the players\' or the planners\'')
  end
end

-- Opponent models wired into the plans (strategy S6, IAMatch.new{reads=true}) ------------------------------------------
-- With reads on, each planner keeps its own opponent model (IAReads.forPlanner, fed IAReads.publicView) and plans with
-- it. Each model is built from the public view alone, with every secret of both sides trapped while it reads; nothing
-- of one side's model reaches the other side's views, its planner's view or rv.team; and a deliberate leak is caught.
local function readsMatch(seed)
  return M.new{mission=IAMissions.aftermath, heroes={'diala', 'fenn'}, seed=seed, plan=true, imperialPlan=true, reads=true,
    rebels={{id='diala-seat', kind='buddy', heroes={'diala'}}, {id='fenn-seat', kind='buddy', heroes={'fenn'}}}}
end

do -- 8a. each planner's model reads only the public view: both sides' secrets, plans and planner memos trapped
  local m = readsMatch(89)
  local basePub, baseFor = RD.publicView, RD.forPlanner
  local reads = {rebel=0, imperial=0}
  local function guarded(fn, ...)
    local armed = arm(m)
    local ok, a, b = pcall(trapped, m, {'rebel', 'imperial'}, {'plan-rebel', 'plan-imperial', 'rebel'}, {'rebel'}, fn, ...)
    disarm(m, armed)
    if not ok then error(a, 0) end
    return a, b
  end
  RD.publicView = function(mm) return guarded(basePub, mm) end
  RD.forPlanner = function(p, view) reads[p.side] = reads[p.side]+1 return guarded(baseFor, p, view) end
  local ok, err = pcall(M.play, m, 3000)
  RD.publicView, RD.forPlanner = basePub, baseFor
  yes(ok, tostring(err))
  yes(reads.rebel>=10 and reads.imperial>=10, 'both models read during play ('..reads.rebel..', '..reads.imperial..')')
  yes(m.plans.rebel.opponent.reads and m.plans.imperial.opponent.reads, 'both planners planned with reads')
  -- and a model handed a view with a secret in it is caught: the Imperial planner's view is refused
  local p = IPLAN.new()
  eq((RD.forPlanner(p, M.planView(m, 'imperial'))), nil, 'the Imperial planner\'s view is not read')
end

do -- 8b. nothing of one side's model reaches the other side's views or rv.team; a deliberate leak is caught
  local m = readsMatch(87)
  local IM, RM = 'S6-IMPERIAL-READS-MARKER', 'S6-REBEL-READS-MARKER'
  local baseFor = RD.forPlanner
  -- plant a marker in each model's reads as it is made, and in the names of what it reads the other side going for
  RD.forPlanner = function(p, view)
    local r, why = baseFor(p, view)
    if r then
      local mark = p.side=='imperial' and IM or RM
      r.marker = mark
      for _,g in ipairs(r.goingFor or {}) do g.name = mark..' '..tostring(g.name) end
    end
    return r, why
  end
  local function leakOf(mm)
    local shared = sharedOK(mm.s)
    local im = tablesOf(mm.plans.imperial.opponent, nil, shared)
    local rm = tablesOf(mm.plans.rebel.opponent, nil, shared)
    for t in pairs(rm) do if im[t] then return 'the two sides\' models share a table' end end
    for _,ctrl in ipairs(mm.rebels) do
      local rv = M.rebelView(mm, ctrl, M.legal(mm))
      if render(rv):find(IM, 1, true) then return 'the Imperial model\'s marker is in '..ctrl.id..'\'s view' end
      if render(rv.team or {}):find(IM, 1, true) then return 'the Imperial model\'s marker is in '..ctrl.id..'\'s rv.team' end
      for t in pairs(tablesOf(rv, nil, shared)) do if im[t] then return 'an Imperial model table in '..ctrl.id..'\'s view' end end
    end
    for t in pairs(tablesOf({M.planView(mm, 'rebel'), RD.publicView(mm)}, nil, shared)) do
      if im[t] then return 'an Imperial model table in the Rebel planner\'s or the public view' end
    end
    local iv = IAView.of(mm, 'imperial')
    if render(iv):find(RM, 1, true) then return 'the Rebel model\'s marker is in the Imperial view' end
    for t in pairs(tablesOf({iv, M.planView(mm, 'imperial'), RD.publicView(mm)}, nil, shared)) do
      if rm[t] then return 'a Rebel model table in an Imperial view or the public view' end
    end
    return nil
  end
  local checks = 0
  local ok, err = pcall(function()
    for step=1,300 do
      if m.over then break end
      M.step(m)
      if step%20==0 and m.plans.imperial.opponent and m.plans.rebel.opponent then
        local why = leakOf(m)
        if why then error(why, 0) end
        checks = checks+1
      end
    end
  end)
  -- a deliberate leak: a Rebel seat's rv.team carrying the Imperial model's reads is caught
  local caught = nil
  if ok then
    local baseView = M.rebelView
    M.rebelView = function(mm, ctrl, legal, extra)
      local rv = baseView(mm, ctrl, legal, extra)
      rv.team = rv.team or {}
      rv.team.leak = mm.plans.imperial.opponent.reads
      return rv
    end
    caught = leakOf(m)
    M.rebelView = baseView
  end
  RD.forPlanner = baseFor
  yes(ok, tostring(err))
  yes(checks>=3, 'checked during play ('..checks..')')
  yes(caught, 'a deliberate leak into rv.team is caught')
end

do -- IAEval.current names the memo in use, so a caller can put it back
  E.use('rebel')
  eq(E.current(), 'rebel')
  E.use('imperial')
  eq(E.current(), 'imperial')
end

print('Imperial Assault player separation tests passed')

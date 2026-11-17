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

do -- IAEval.current names the memo in use, so a caller can put it back
  E.use('rebel')
  eq(E.current(), 'rebel')
  E.use('imperial')
  eq(E.current(), 'imperial')
end

print('Imperial Assault player separation tests passed')

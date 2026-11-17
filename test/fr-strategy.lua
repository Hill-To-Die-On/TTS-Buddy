-- Checks on Buddy's Flamme Rouge strategy (tts/flamme-rouge/strategy.lua), phase S9 of docs/strategy.md: the lean
-- round used by the rollouts against the rules engine, the landing-square and slipstream preview against hand-worked
-- positions, the run-in worked out from the cards left, the plan never reading another seat's hand (paired views),
-- determinism, re-planning once a round, the words, and the planning time a round. Fixture tracks are original.
-- src/run-lua.js passes the files in tts/flamme-rouge/strategy-files.json as arguments, in order.
local files = {...}
if #files==0 then
  files = {'tts/workshop/json.lua', 'tts/flamme-rouge/rules.lua', 'tts/strategy/core.lua', 'tts/strategy/explain.lua',
    'tts/flamme-rouge/strategy.lua'}
end
for _,file in ipairs(files) do dofile(file) end
local FR, P = FlammeRouge, FRStrategy
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function deepEq(a, b, path)
  path = path or 'value'
  if type(a)~=type(b) then return false, path..': '..type(a)..' ~= '..type(b) end
  if type(a)~='table' then
    if a==b or (a~=a and b~=b) then return true end
    return false, path..': '..tostring(a)..' ~= '..tostring(b)
  end
  for k,v in pairs(a) do local ok, why = deepEq(v, b[k], path..'.'..tostring(k)) if not ok then return false, why end end
  for k in pairs(b) do if a[k]==nil then return false, path..'.'..tostring(k)..' missing' end end
  return true
end
local function copy(v) if type(v)~='table' then return v end local out = {} for k,x in pairs(v) do out[k] = copy(x) end return out end
local MOD = 2147483647
local function generator(seed)
  local x = seed % MOD
  return function(n) x = (x*48271)%MOD; return x%n+1 end
end

-- A view as Buddy's seat gets it (the fields src/flamme-rouge.js validateView keeps), from rider positions.
local function view(o)
  local riders = {}
  for _,id in ipairs(FR.riderIds) do
    local p = (o.at or {})[id] or {0, 0}
    riders[#riders+1] = {id=id, team=string.match(id, '^(%a+)'), kind=string.match(id, '(%a)$'), pos=p[1], lane=p[2]}
  end
  return {ok=true, protocol=1, game='flamme-rouge', matchId=o.matchId or 'fixture', revision=1, phase='energy',
    round=o.round or 1, track=o.track or {length=30, startArea=4, finishLine=25, ascent=o.ascent, descent=o.descent},
    riders=riders, humanCommitted={R=false, S=false}, lastRound=o.lastRound,
    you={hand=o.hand, committed=o.committed or {}, decks=o.decks or {R={draw=15, recycled={}}, S={draw=15, recycled={}}}}}
end

-- 1. The rollouts' lean round matches the rules engine's, move for move ------------------------------------------------
do
  local nextf = generator(20261117)
  local tracks = {FR.track{length=40, startArea=4, finishLine=34}}
  for t=1,5 do
    local ascent, descent = {}, {}
    for sq=1,40 do
      local r = nextf(10)
      if r==1 then ascent[#ascent+1] = sq elseif r==2 then descent[#descent+1] = sq end
    end
    tracks[#tracks+1] = FR.track{length=40, startArea=4, finishLine=34, ascent=ascent, descent=descent}
  end
  local checked, crossed, slipped = 0, 0, 0
  for n=1,3000 do
    local track = tracks[(n%#tracks)+1]
    local s = {track=track, riders={}, decks={}, committed={}, phase='energy', round=1}
    local taken = {}
    local pos, lane, cards = {}, {}, {}
    local base = nextf(24)
    for i,id in ipairs(FR.riderIds) do
      local sq, l = 0, 0
      if nextf(12)>1 then
        repeat sq = base+nextf(8); l = nextf(2) until not taken[sq..':'..l]
        -- the right lane fills first, as the engine places riders
        if l==2 and not taken[sq..':1'] then l = 1 end
        taken[sq..':'..l] = true
      end
      s.riders[id] = {team=string.match(id, '^(%a+)'), kind=string.match(id, '(%a)$'), pos=sq, lane=l}
      s.decks[id] = {draw={}, recycled={}, played=0, exhausted=0}
      pos[i], lane[i] = sq, l
      if sq>0 and nextf(8)>1 then cards[i] = 1+nextf(9); s.committed[id] = cards[i] end
    end
    local before = copy(pos)
    FR.resolveRound(s)
    local exhausted = {}
    local lead = P.simRound(track, pos, lane, cards, exhausted)
    for i,id in ipairs(FR.riderIds) do
      eq(pos[i], s.riders[id].pos, 'round '..n..' '..id..' square')
      eq(lane[i], s.riders[id].lane, 'round '..n..' '..id..' lane')
    end
    if s.phase=='finished' then
      crossed = crossed+1
      eq(FR.riderIds[lead], s.finishOrder[1], 'round '..n..' winner')
    else
      assert(lead==nil, 'round '..n..': nobody crossed')
      local tired = {}
      for _,id in ipairs(s.lastRound.exhausted) do tired[id] = true end
      for i,id in ipairs(FR.riderIds) do eq(exhausted[i], tired[id]==true, 'round '..n..' '..id..' exhaustion') end
      for i,id in ipairs(FR.riderIds) do
        local moved = s.lastRound.moves
        for _,m in ipairs(moved) do if m.rider==id and pos[i]>m.to then slipped = slipped+1 end end
      end
    end
    checked = checked+1
  end
  assert(crossed>50 and slipped>200, 'the random rounds cover crossings ('..crossed..') and slipstreams ('..slipped..')')
  print('Lean round matches the rules engine on '..checked..' random rounds ('..crossed..' with a crossing, '..
    slipped..' slipstream moves)')
end

-- 2. The landing-square and slipstream preview, against hand-worked positions ---------------------------------------------
do
  -- Flat. Buddy's Rouleur on 10, the other Rouleur on 14 (lane 1).
  local v = view{at={['buddy-R']={10, 1}, ['human-R']={14, 1}}}
  local function check(card, want)
    local got = P.preview(v, 'buddy-R', card)
    for k,x in pairs(want) do eq(got[k], x, 'card '..card..' '..k) end
  end
  -- A 2 lands on 12, a gap of one square to the rider on 14: the slipstream carries it to 13, sheltered.
  check(2, {move=2, land=12, final=13, slip=1, exhausted=false, blocked=0, crosses=false})
  -- A 3 lands right behind on 13: sheltered, nothing gained.
  check(3, {land=13, final=13, slip=0, exhausted=false})
  -- A 4 lands beside the other Rouleur on 14, in the left lane: both at the front, so an exhaustion card.
  check(4, {land=14, lane=2, final=14, exhausted=true})
  -- A 6 lands on 16 and pulls the other Rouleur up behind it on 15; Buddy's rider takes the wind.
  check(6, {land=16, final=16, slip=0, exhausted=true})
  -- Blocked: both lanes on 14 are full, so a 4 stops on 13.
  local full = view{at={['buddy-R']={10, 1}, ['human-R']={14, 1}, ['human-S']={14, 2}}}
  local b = P.preview(full, 'buddy-R', 4)
  eq(b.land, 13, 'blocked landing'); eq(b.blocked, 1, 'squares lost'); eq(b.exhausted, false, 'sheltered behind the pair')
  -- A climb from 13 to 16: a 7 is capped at 5 (to 15), and a rider on a climb gets no slipstream to the rider on 17.
  local hill = view{at={['buddy-R']={10, 1}, ['human-R']={17, 1}}, ascent={13, 14, 15, 16}}
  local h = P.preview(hill, 'buddy-R', 7)
  eq(h.move, 5, 'capped move'); eq(h.capped, true, 'capped'); eq(h.land, 15, 'climb landing')
  eq(h.slip, 0, 'no slipstream on a climb'); eq(h.exhausted, true, 'alone on the climb')
  -- The same 5 on the flat would have been pulled up to 16.
  local flat = P.preview(view{at={['buddy-R']={10, 1}, ['human-R']={17, 1}}}, 'buddy-R', 5)
  eq(flat.final, 16, 'flat slipstream'); eq(flat.exhausted, false, 'sheltered on the flat')
  -- A descent: starting on one raises a 2 to 5.
  local down = P.preview(view{at={['buddy-R']={10, 1}}, descent={10, 11}}, 'buddy-R', 2)
  eq(down.move, 5, 'raised move'); eq(down.raised, true, 'raised'); eq(down.land, 15, 'descent landing')
  -- The finish: from 22 a 5 crosses the line after 25 by two squares.
  local fin = P.preview(view{at={['buddy-R']={22, 1}, ['human-R']={20, 1}}}, 'buddy-R', 5)
  eq(fin.crosses, true, 'crosses'); eq(fin.past, 2, 'squares past the line')
  print('Preview tests passed (slipstream, shelter, blocking, climbs, descents and the finish)')
end

-- 3. The run-in starts from the cards left, not a fixed number ------------------------------------------------------------
do
  local all = {[2]=3, [3]=3, [4]=3, [5]=3, [9]=3}
  local s3 = P.schedule(all, 40, {alpha=3})
  eq(s3.hold, 9, 'holds the 9s'); eq(s3.held, 3, 'three held'); eq(s3.runIn, 36, 'run-in for three 9s')
  local one = {[2]=3, [3]=3, [4]=3, [5]=3, [9]=1}
  eq(P.schedule(one, 40, {alpha=3}).runIn, 12, 'run-in for one 9')
  local none = {[2]=3, [3]=3, [4]=1, [5]=2}
  local s0 = P.schedule(none, 40, {alpha=3})
  eq(s0.hold, 5, 'with no 9s left the 5s are held'); eq(s0.runIn, 16, 'run-in for two 5s')
  eq(P.schedule(all, 30, {alpha=3}).sprint, true, 'within the run-in')
  eq(P.schedule(one, 30, {alpha=3}).sprint, false, 'one 9 left: not yet')
  eq(P.schedule(one, 30, {alpha=3}, true).sprint, true, 'a run-in once started stays started')
  -- In a plan: the same position, but in one race the Sprinteur has already spent two of its 9s.
  local at = {['buddy-R']={40, 1}, ['buddy-S']={44, 1}, ['human-R']={41, 1}, ['human-S']={42, 1}}
  local track = {length=78, startArea=5, finishLine=73}
  -- Both races have seen the first two rounds; one Sprinteur played a 2 and a 3, the other two 9s.
  local function planAfter(cards)
    local mem = P.memory()
    P.observe(mem, view{matchId='runin', round=2, track=track, at=at,
      lastRound={round=1, moves={{rider='buddy-S', card=cards[1], from=30, to=34}}, exhausted={}}})
    return P.plan(view{matchId='runin', round=3, track=track, at=at,
      lastRound={round=2, moves={{rider='buddy-S', card=cards[2], from=34, to=44}}, exhausted={}},
      decks={R={draw=11, recycled={3, 3, 4}}, S={draw=10, recycled={2, 2, 3}}}}, mem)
  end
  local a, b = planAfter({2, 3}), planAfter({9, 9})
  local ra, rb = a.schedule.S.runIn, b.schedule.S.runIn
  assert(ra~=rb, 'the run-in changes with the cards left ('..tostring(ra)..')')
  assert(rb<ra and rb<20, 'with one 9 left the run-in is short: '..tostring(rb)..' against '..tostring(ra))
  assert(ra~=34 and ra~=30, "not the tuned rules player's fixed 34 or 30")
  eq(b.schedule.S.held, 1, 'one 9 held')
  print('Run-in tests passed (Sprinteur run-in '..tostring(ra)..' with three 9s left, '..tostring(rb)..' with one)')
end

-- 4. The plan never reads another seat's hand before the reveal (paired views) -----------------------------------------
-- Two races with the same seat decks; the other team's decks are shuffled differently, so it holds a different hand,
-- has a different card face down and a different deck order. The seat's view, plan and advice must not change.
local function seatView(s)
  local v = FR.view(s, 'buddy')
  v.ok, v.protocol, v.status, v.busy = true, 1, 'running', false
  v.humanCommitted = {R=s.committed['human-R']~=nil, S=s.committed['human-S']~=nil}
  return v
end
do
  -- Each rider's deck has its own shuffle stream (as test/bench/fr-bench-engine.lua), set before every draw, so the
  -- seat's decks shuffle the same way in both races whatever the other team does.
  local function draw(s, t, k) s.shuffle = s.streams[t..'-'..k]; return FR.draw(s, t, k) end
  local function race(humanSeed)
    local streams = {}
    for i,id in ipairs(FR.riderIds) do
      local seed = 77+i
      if string.sub(id, 1, 5)=='human' then seed = humanSeed+i end
      local nextf = generator(seed*7919+i)
      streams[id] = function(list) for j=#list,2,-1 do local k = nextf(j); list[j], list[k] = list[k], list[j] end end
    end
    local made = 0
    local s = FR.new{track=FR.avenueCorsoPaseo().track, matchId='paired', first='human', shuffle=function(list)
      made = made+1; streams[FR.riderIds[made]](list)
    end}
    s.streams = streams
    assert(FR.place(s, 'human', 'R', 5) and FR.place(s, 'human', 'S', 5) and FR.place(s, 'buddy', 'R', 4) and
      FR.place(s, 'buddy', 'S', 4))
    -- The other team draws and puts a card face down for its Rouleur, then draws for its Sprinteur.
    assert(draw(s, 'human', 'R') and FR.commit(s, 'human', 1) and draw(s, 'human', 'S'))
    assert(draw(s, 'buddy', 'R'))
    return s
  end
  local s1, s2 = race(1), race(500)
  local ok1 = deepEq(s1.hands.human, s2.hands.human)
  assert(not ok1 and s1.committed['human-R']~=s2.committed['human-R'], 'the paired races differ in the secret hand')
  local v1, v2 = seatView(s1), seatView(s2)
  local same, why = deepEq(v1, v2)
  assert(same, "the seat's views are the same: "..tostring(why))
  local a1, a2 = P.advise(v1, P.memory()), P.advise(v2, P.memory())
  local ok, diff = deepEq(a1, a2, 'advice')
  assert(ok, "a secret hand changed the plan: "..tostring(diff))
  -- And the test can fail: a different hand of the seat's own does change the advice.
  local v3 = copy(v1)
  v3.you.hand.cards = {7, 7, 7, 6}
  local a3 = P.advise(v3, P.memory())
  assert(not deepEq(a1.cards, a3.cards), "the seat's own hand changes the advice")
  -- Mid-race: copy a race and change only the other team's secrets (deck order, recycled pile, face-down card).
  local s = race(1)
  FR.commit(s, 'human', 1); FR.commit(s, 'buddy', 1)
  for _=1,4 do
    for _,t in ipairs({'human', 'buddy'}) do
      for _,k in ipairs({'R', 'S'}) do if draw(s, t, k) then FR.commit(s, t, 1) end end
    end
  end
  assert(s.phase=='energy' and s.round>=4, 'mid-race')
  assert(draw(s, 'human', 'R') and FR.commit(s, 'human', 2) and draw(s, 'buddy', 'S'))
  local t = copy(s)
  local d = t.decks['human-R']
  for i=1,math.floor(#d.draw/2) do d.draw[i], d.draw[#d.draw+1-i] = d.draw[#d.draw+1-i], d.draw[i] end
  local swapped = false
  for i,c in ipairs(d.recycled) do
    if c~=t.committed['human-R'] and not swapped then d.recycled[i], t.committed['human-R'] = t.committed['human-R'], c; swapped = true end
  end
  assert(swapped, 'the face-down card was changed')
  local m1, m2 = P.memory(), P.memory()
  local w1, w2 = seatView(s), seatView(t)
  assert(deepEq(w1, w2), 'mid-race views are the same')
  ok, diff = deepEq(P.advise(w1, m1), P.advise(w2, m2), 'advice')
  assert(ok, 'a secret changed the plan mid-race: '..tostring(diff))
  print('Separation tests passed (a secret hand, face-down card or deck order never changes the plan)')
end

-- 5. Deterministic, re-planned once a round after the reveal, explained ----------------------------------------------------
do
  local track = {length=78, startArea=5, finishLine=73}
  local at = {['buddy-R']={30, 1}, ['buddy-S']={29, 1}, ['human-R']={31, 1}, ['human-S']={28, 1}}
  local v = view{matchId='same', round=6, track=track, at=at, hand={rider='R', cards={3, 5, 6, 7}},
    decks={R={draw=3, recycled={4, 4, 5, 3}}, S={draw=8, recycled={2, 3}}}}
  local a, b = P.advise(v, P.memory()), P.advise(copy(v), P.memory())
  assert(deepEq(a, b), 'the same view always gives the same advice')
  local mem = P.memory()
  local first = P.plan(v, mem)
  local again = P.plan(copy(v), mem)
  assert(first==again, 'planned once a round')
  local next = copy(v)
  next.round = 7
  next.lastRound = {round=6, moves={{rider='buddy-R', card=5, from=25, to=30}}, exhausted={'buddy-R'}}
  local later = P.plan(next, mem)
  assert(later~=first and mem.planRound==7, 're-planned after the reveal')
  eq(mem.exhausted['buddy-R'], 1, 'the exhaustion taken is seen')
  -- The adapter fits the shared core's contract.
  local sit = StrategyCore.situation(P.adapter(mem), next)
  eq(#sit.pieces, 2, 'two riders'); eq(sit.pieces[1].name, 'Rouleur'); eq(sit.pieces[2].name, 'Sprinteur')
  eq(sit.pieces[1].exhaustion, 1, 'the Rouleur holds one exhaustion card')
  eq(sit.objective.finish.value, 1, 'crossing first is the goal')
  eq(#sit.features.groups, 1, 'one group of riders'); eq(sit.clock.now, 7, 'the clock')
  local intents = StrategyCore.intents(later)
  eq(#intents, 2, 'an intent for each rider')
  -- The words.
  local lines = P.lines(later)
  assert(string.match(lines[1], '^Plan: .+ %(%d+%% to win%)%.$'), 'plan line: '..lines[1])
  eq(#lines, 3, 'a line for each rider')
  local worded = P.lines({why={template={name='protect the Sprinteur'}, clock={chance=0.54}, schedule={
    {rider='R', name='Rouleur', task='escort', runIn=20, held=3, hold=7},
    {rider='S', name='Sprinteur', task='work', behind='Rouleur', runIn=12, held=1, hold=9}}}})
  eq(worded[1], 'Plan: protect the Sprinteur (54% to win).')
  eq(worded[2], 'Rouleur sets the pace until 20 out, holding its 7s.')
  eq(worded[3], 'Sprinteur sits in behind the Rouleur until 12 out, holding its 9s.')
  print('Plan tests passed (deterministic, re-planned once a round, the core contract and the words)')
end

-- 6. Planning time a round ------------------------------------------------------------------------------------------------
-- The longest case: the first round of a race on the introductory course, both decks full, and a plan plus a card
-- choice for each rider. The budget is 2 s; this reports what it takes.
do
  local track = {length=78, startArea=5, finishLine=73}
  local at = {['buddy-R']={4, 1}, ['buddy-S']={4, 2}, ['human-R']={5, 1}, ['human-S']={5, 2}}
  local worst, total = 0, 0
  for trial=1,3 do
    local mem = P.memory()
    local started = os.clock()
    P.advise(view{matchId='time'..trial, round=1, track=track, at=at, hand={rider='R', cards={3, 5, 6, 7}},
      decks={R={draw=11, recycled={}}, S={draw=15, recycled={}}}}, mem)
    P.advise(view{matchId='time'..trial, round=1, track=track, at=at, hand={rider='S', cards={2, 4, 5, 9}},
      committed={R=5}, decks={R={draw=11, recycled={3, 6, 7}}, S={draw=11, recycled={}}}}, mem)
    local took = os.clock()-started
    worst, total = math.max(worst, took), total+took
  end
  assert(worst<2, 'planning a round took '..worst..' s')
  print(string.format('Planning time a round: %.0f ms on average, %.0f ms at worst (first round, full decks)',
    1000*total/3, 1000*worst))
end

print('Flamme Rouge strategy tests passed')

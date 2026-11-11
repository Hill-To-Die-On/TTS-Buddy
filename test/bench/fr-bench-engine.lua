-- Offline Flamme Rouge races for the model benchmark (test/bench, never part of npm test or the table agent).
-- Uses the real rules engine (tts/flamme-rouge/rules.lua) with its own decks, and gives each team the same view
-- Buddy gets at the table, from that team's side: its riders are "buddy", the other team's are "human", and only
-- its own hand, face-down cards and decks are included. Each rider deck has its own seeded shuffle stream, so a
-- deck's order never depends on the other team's moves, and both races of a seed get the same shuffles.
Bench = {}
local FR, J = FlammeRouge, Workshop.json
local MOD = 2147483647
local KINDS = {'R', 'S'}

-- Park-Miller generator: deterministic in Fengari and small enough to keep exact.
local function generator(seed)
  local x = math.floor(seed) % MOD
  if x<=0 then x = x+MOD-1 end
  return function(n) x = (x*48271)%MOD; return x%n+1 end
end
local function shuffler(next)
  return function(list) for i=#list,2,-1 do local j = next(i); list[i], list[j] = list[j], list[i] end end
end

-- deckSeedsJson optionally fixes a rider's stream, for tests: {"buddy-R": 11, ...}.
function Bench.new(seed, first, deckSeedsJson)
  local fixed = deckSeedsJson and J.decode(deckSeedsJson) or {}
  local streams = {}
  for i,id in ipairs(FR.riderIds) do streams[id] = shuffler(generator(fixed[id] or (seed*7919+i*104729))) end
  local made = 0
  local s = FR.new{track=FR.avenueCorsoPaseo().track, matchId='bench-'..math.floor(seed), first=first or 'human',
    shuffle=function(list) made = made+1; streams[FR.riderIds[made]](list) end}
  Bench.s, Bench.streams = s, streams
  return 'ok'
end

local function other(team) return team=='human' and 'buddy' or 'human' end
local function seen(team, id)
  local t, k = string.match(id, '^(%a+)%-(%a)$')
  return (t==team and 'buddy' or 'human')..'-'..k
end
local function list(t) local out = J.array({}) for i,v in ipairs(t or {}) do out[i] = v end return out end

function Bench.view(team)
  local s = Bench.s
  local v = FR.view(s, team)
  local byId = {}
  for _,r in ipairs(v.riders) do byId[seen(team, r.id)] = r end
  local riders = J.array({})
  for _,id in ipairs({'human-R', 'human-S', 'buddy-R', 'buddy-S'}) do
    local r = byId[id]
    riders[#riders+1] = {id=id, team=string.match(id, '^(%a+)'), kind=r.kind, pos=r.pos, lane=r.lane}
  end
  local rev, legal = tostring(s.revision), J.array({})
  for _,a in ipairs(FR.legal(s, team)) do
    if a.type=='place' then legal[#legal+1] = {id=rev..':place:'..a.rider..':'..a.square, type='place', rider=a.rider, square=a.square}
    elseif a.type=='draw' then legal[#legal+1] = {id=rev..':draw:'..a.rider, type='draw', rider=a.rider}
    else
      local hand = s.hands[team]
      legal[#legal+1] = {id=rev..':commit:'..a.slot, type='commit', rider=hand.rider, slot=a.slot, card=hand.cards[a.slot]}
    end
  end
  local you = {committed={R=J.null, S=J.null}, decks={}}
  for _,k in ipairs(KINDS) do
    if v.you.committed[k] then you.committed[k] = v.you.committed[k] end
    you.decks[k] = {draw=v.you.decks[k].draw, recycled=list(v.you.decks[k].recycled)}
  end
  if v.you.hand then you.hand = {rider=v.you.hand.rider, cards=list(v.you.hand.cards)} end
  local opponent = other(team)
  local lastRound = J.null
  if v.lastRound then
    local moves, exhausted = J.array({}), J.array({})
    for i,m in ipairs(v.lastRound.moves) do moves[i] = {rider=seen(team, m.rider), card=m.card, from=m.from, to=m.to} end
    for i,id in ipairs(v.lastRound.exhausted or {}) do exhausted[i] = seen(team, id) end
    lastRound = {round=v.lastRound.round, moves=moves, exhausted=exhausted}
  end
  local finishOrder = J.null
  if v.finishOrder then finishOrder = J.array({}); for i,id in ipairs(v.finishOrder) do finishOrder[i] = seen(team, id) end end
  local waiting = #legal>0 and 'buddy' or v.phase=='finished' and 'nothing' or v.phase=='placement' and 'human-placement' or 'human-cards'
  return J.encode({ok=true, protocol=1, game='flamme-rouge', matchId=s.matchId, revision=s.revision, phase=v.phase,
    status='running', busy=false, round=v.round, waitingFor=waiting, note='', seats={human='Red', buddy='Green'},
    track=v.track, riders=riders, humanCommitted={R=s.committed[opponent..'-R']~=nil, S=s.committed[opponent..'-S']~=nil},
    you=you, legalActions=legal, lastRound=lastRound, announcements=J.array({}),
    winner=v.winner and (v.winner==team and 'buddy' or 'human') or J.null, finishOrder=finishOrder})
end

-- Applies one of the IDs from that team's legalActions. 'stale' if the race has moved on since.
function Bench.act(team, actionId)
  local s = Bench.s
  local rev, kind, rest = string.match(actionId, '^(%d+):(%a+):(.+)$')
  if tonumber(rev)~=s.revision then return 'stale' end
  local ok = false
  if kind=='place' then
    local rider, square = string.match(rest, '^(%a):(%d+)$')
    ok = FR.place(s, team, rider, tonumber(square))
  elseif kind=='draw' then
    s.shuffle = Bench.streams[team..'-'..rest]
    ok = FR.draw(s, team, rest)
  elseif kind=='commit' then
    ok = FR.commit(s, team, tonumber(rest))
  end
  return ok and 'applied' or 'rejected'
end

function Bench.state()
  local s = Bench.s
  local positions = {}
  for id,r in pairs(s.riders) do positions[id] = r.pos end
  return J.encode({phase=s.phase, round=s.round, winner=s.winner or J.null, finishOrder=s.finishOrder and list(s.finishOrder) or J.null,
    positions=positions, finishLine=s.track.finishLine})
end

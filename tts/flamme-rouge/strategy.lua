-- Buddy's Flamme Rouge strategy (docs/strategy.md, section 1.4; phase S9): the game's adapter for the shared strategy
-- core, and the planner that turns it into an energy schedule for the seat's two riders.
--
-- Pure Lua 5.2 with no Tabletop Simulator calls. It needs FlammeRouge (rules.lua) and StrategyCore (core.lua) loaded
-- first; load order is in tts/flamme-rouge/strategy-files.json. It runs on the Node side (src/fr-strategy.js) and in
-- the benchmarks, never on the table.
--
-- What one seat may know, and nothing else, goes in: the validated view Buddy gets at the table (src/flamme-rouge.js,
-- validateView), from the seat's side, so its riders are buddy-R and buddy-S and the other team's are human-R and
-- human-S. That view holds the public race, the seat's own hand, face-down cards and decks, and the last round's
-- revealed cards and exhaustion. The other team's hand, face-down cards and deck order are never in it, so nothing here
-- can read them; test/fr-strategy.lua checks it with paired views.
--
-- The words (docs/strategy.md, 1.1) as Flamme Rouge has them:
--   pieces      the seat's Rouleur and Sprinteur; their capability is their cards left (draw pile, recycled pile and
--               hand) and the exhaustion cards they hold.
--   objectives  first across the line (the goal, worth 1), energy for the run-in and the slipstream (worth nothing on
--               their own).
--   features    climbs (cards capped at 5, no slipstream), descents (cards raised to 5), the finish line and the gaps
--               between groups of riders.
--   clock       squares to the line against the cards left.
--   templates   protect the Sprinteur, breakaway, sit in and sprint. Each is an energy schedule for both riders.
--   plan        the template with the best chance that the seat's best rider crosses first, estimated by rollouts.
--
-- The calls.
--   FRStrategy.memory()                    -> a seat's memory: what it has seen revealed, and its current plan.
--   FRStrategy.observe(mem, view)          -> reads the last round's revealed cards and exhaustion (public facts).
--   FRStrategy.adapter(mem)                -> the StrategyCore adapter for this seat (pieces, objectives, features,
--                                             clock, templates, steer, observe, explain).
--   FRStrategy.preview(view, riderId, card)-> where a card takes a rider if every other rider stood still.
--   FRStrategy.schedule(cards, toCross, role, sprinting) -> one rider's energy schedule from the cards it has left.
--   FRStrategy.plan(view, mem, settings)   -> the plan for this round (re-planned once a round, after the reveal).
--   FRStrategy.advise(view, mem, settings) -> the plan, and for the hand on offer each card's chance, preview and
--                                             steer term for the floor (src/flamme-rouge.js adds the terms).
--   FRStrategy.lines(plan)                 -> short British English lines for table chat.
--
-- No random numbers are drawn from anything a player can see or influence. Rollouts shuffle the unknown cards with a
-- Park-Miller generator seeded from the planner's own reading of the position (match, round, rider and hand), so the
-- same view always gives the same plan and the same advice.
FRStrategy = FRStrategy or {}
local P = FRStrategy
local FR = FlammeRouge
local KINDS = {'R', 'S'}
local NAMES = {R='Rouleur', S='Sprinteur'}
local MOD = 2147483647
local INF = math.huge

P.DEFAULTS = {
  worlds = 24,         -- rollouts for each candidate card and each template
  cap = 40,            -- rounds simulated at most in one rollout
  weight = 100,        -- the steer term for each unit of chance (so one point is one percentage point)
  schedule = 1,        -- the steer term for the card that matches the energy schedule, times the intent's weight
  switchMargin = 0.1,  -- a new template replaces the current one only when its chance is this share better
}
local WHOLE = {worlds=true, cap=true}

-- The planner's settings merged over DEFAULTS; nil and why for an unknown name or a value out of range.
function P.settings(t)
  local out = {}
  for k,v in pairs(P.DEFAULTS) do out[k] = v end
  for k,v in pairs(t or {}) do
    if P.DEFAULTS[k]==nil then return nil, 'unknown setting '..tostring(k) end
    if type(v)~='number' or v~=v or v<0 or v>1000 then return nil, k..' must be a number from 0 to 1000' end
    if WHOLE[k] and v~=math.floor(v) then return nil, k..' must be a whole number' end
    out[k] = v
  end
  if out.worlds<1 then return nil, 'worlds must be at least 1' end
  if out.cap<1 then return nil, 'cap must be at least 1' end
  return out
end

-- Small helpers ---------------------------------------------------------------------------------------------------------
local function list(v) if type(v)=='table' then return v end return {} end
local function copy(t) local out = {} for i,v in ipairs(t or {}) do out[i] = v end return out end
local function counts(t) local c = {} for _,v in ipairs(t or {}) do c[v] = (c[v] or 0)+1 end return c end
local function size(c) local n = 0 for _,k in pairs(c) do n = n+k end return n end
-- A count table as a sorted list, highest first.
local function cardsOf(c)
  local values = {}
  for v,k in pairs(c) do if k>0 then values[#values+1] = v end end
  table.sort(values, function(a, b) return a>b end)
  local out = {}
  for _,v in ipairs(values) do for _=1,c[v] do out[#out+1] = v end end
  return out
end
local function mean(t) if #t==0 then return 0 end local s = 0 for _,v in ipairs(t) do s = s+v end return s/#t end
local function team(id) return string.match(id, '^(%a+)%-') end
local function kindOf(id) return string.match(id, '%-(%a)$') end

-- Park-Miller generator (as test/bench/fr-bench-engine.lua) and a Fisher-Yates shuffle on it.
local function generator(seed)
  local x = math.floor(seed) % MOD
  if x<=0 then x = x+MOD-1 end
  return function(n) x = (x*48271)%MOD; return x%n+1 end
end
local function shuffle(t, nextf) for i=#t,2,-1 do local j = nextf(i); t[i], t[j] = t[j], t[i] end end
local function hash(s)
  local h = 5381
  for i=1,#s do h = (h*33+string.byte(s, i)) % MOD end
  return h
end

-- The track, with any climbs and descents the view carries (protocol version 1 sends none: the course is flat).
local function trackOf(view)
  local t = view.track or {}
  local ascent, descent = list(t.ascent), list(t.descent)
  if type(t.terrain)=='table' then
    for sq,kind in pairs(t.terrain) do
      if kind=='ascent' then ascent[#ascent+1] = tonumber(sq) elseif kind=='descent' then descent[#descent+1] = tonumber(sq) end
    end
  end
  return FR.track{length=t.length or 0, startArea=t.startArea or 0, finishLine=t.finishLine or 0, ascent=ascent, descent=descent}
end

local function riderOf(view, id)
  for _,r in ipairs(list(view.riders)) do if r.id==id then return r end end
  return nil
end
local function toCross(view, id) local r = riderOf(view, id) return (view.track.finishLine or 0)+1-(r and r.pos or 0) end

-- Memory: what the seat has seen revealed --------------------------------------------------------------------------------
function P.memory()
  return {match=nil, round=-1, seen={}, played={}, exhausted={}, sprint={}, plan=nil, planRound=nil, partial=false, facts={}}
end

local function reset(mem, match)
  mem.match, mem.round, mem.seen, mem.played, mem.exhausted = match, -1, {}, {}, {}
  mem.sprint, mem.plan, mem.planRound, mem.partial, mem.facts = {}, nil, nil, false, {}
end

-- Reads the last round's revealed cards and exhaustion cards: public facts, the same for every seat. A new match, or
-- a round number lower than the last one seen, starts the memory afresh.
function P.observe(mem, view)
  if view.matchId~=mem.match or (view.round or 0)<mem.round then reset(mem, view.matchId) end
  mem.round = view.round or 0
  local last = view.lastRound
  if type(last)=='table' and type(last.round)=='number' and not mem.seen[last.round] then
    mem.seen[last.round] = true
    for _,m in ipairs(list(last.moves)) do
      local t = mem.played[m.rider] or {}
      t[#t+1] = m.card
      mem.played[m.rider] = t
      mem.facts[#mem.facts+1] = {kind='revealed', round=last.round, rider=m.rider, card=m.card}
    end
    for _,id in ipairs(list(last.exhausted)) do
      mem.exhausted[id] = (mem.exhausted[id] or 0)+1
      mem.facts[#mem.facts+1] = {kind='exhausted', round=last.round, rider=id}
    end
  end
  local seen = 0
  for _ in pairs(mem.seen) do seen = seen+1 end
  mem.partial = seen<math.max(0, (view.round or 1)-1)
end

-- A rider's cards still to come, as counts: its deck and every exhaustion card taken, less the cards revealed.
-- Exhaustion cards a rider still holds: those taken, less any played (a played 2 beyond the deck's own 2s).
local function exhaustionHeld(mem, id)
  local natural = counts(FR.decks[kindOf(id)])[FR.EXHAUSTION] or 0
  local played = 0
  for _,v in ipairs(mem.played[id] or {}) do if v==FR.EXHAUSTION then played = played+1 end end
  return math.max(0, (mem.exhausted[id] or 0)-math.max(0, played-natural))
end

local function unseen(mem, id)
  local c = counts(FR.decks[kindOf(id)])
  c[FR.EXHAUSTION] = (c[FR.EXHAUSTION] or 0)+(mem.exhausted[id] or 0)
  for _,v in ipairs(mem.played[id] or {}) do c[v] = (c[v] or 0)-1 end
  for v,k in pairs(c) do if k<0 then c[v] = 0 end end
  return c
end

-- One of the seat's own riders: the draw pile's make-up (its order is unknown even to the seat), the recycled pile,
-- the hand if this rider's, and the card already face down this round.
local function ownDeck(view, mem, kind)
  local id = 'buddy-'..kind
  local c = unseen(mem, id)
  local committed = view.you and view.you.committed and view.you.committed[kind] or nil
  if committed then c[committed] = (c[committed] or 0)-1 end
  local hand = {}
  if view.you and view.you.hand and view.you.hand.rider==kind then hand = copy(view.you.hand.cards) end
  local deck = view.you and view.you.decks and view.you.decks[kind] or {draw=0, recycled={}}
  local recycled = copy(deck.recycled)
  for _,v in ipairs(recycled) do c[v] = (c[v] or 0)-1 end
  for _,v in ipairs(hand) do c[v] = (c[v] or 0)-1 end
  for v,k in pairs(c) do if k<0 then c[v] = 0 end end
  -- With a gap in the memory (a round not seen), the make-up is fitted to the count the view gives: the lowest cards
  -- go first (a schedule plays them early and holds the top ones), and exhaustion cards fill a shortfall.
  local want = deck.draw or 0
  local keep = exhaustionHeld(mem, id)
  for _,v in ipairs(recycled) do if v==FR.EXHAUSTION then keep = keep-1 end end
  for _,v in ipairs(hand) do if v==FR.EXHAUSTION then keep = keep-1 end end
  while size(c)>want do
    local low = nil
    for v,k in pairs(c) do
      if k>0 and (low==nil or v<low) and not (v==FR.EXHAUSTION and k<=keep) then low = v end
    end
    if low==nil then break end
    c[low] = c[low]-1
  end
  if size(c)<want then c[FR.EXHAUSTION] = (c[FR.EXHAUSTION] or 0)+(want-size(c)) end
  local left = {}
  for v,k in pairs(c) do left[v] = k end
  for _,v in ipairs(recycled) do left[v] = (left[v] or 0)+1 end
  for _,v in ipairs(hand) do left[v] = (left[v] or 0)+1 end
  return {id=id, kind=kind, draw=cardsOf(c), recycled=recycled, hand=hand, committed=committed, left=left}
end

-- The adapter's pieces, objectives, features and clock --------------------------------------------------------------------
local function piecesOf(view, mem)
  local out = {}
  for _,kind in ipairs(KINDS) do
    local d = ownDeck(view, mem, kind)
    local r = riderOf(view, d.id) or {pos=0}
    out[#out+1] = {id=d.id, name=NAMES[kind], kind=kind, acts=1, pos=r.pos, toCross=toCross(view, d.id),
      cards=d.left, exhaustion=exhaustionHeld(mem, d.id), deck=d}
  end
  return out
end

local function bestProgress(view)
  local t, best = view.track, 0
  for _,r in ipairs(list(view.riders)) do
    if r.team=='buddy' and t.finishLine and t.finishLine>0 then best = math.max(best, r.pos/(t.finishLine+1)) end
  end
  return math.min(1, best)
end

local function objectivesOf(view)
  return {
    {id='finish', name='first across the line', value=1, progress=bestProgress(view), needs={}},
    {id='runin', name='energy for the run-in', value=0, progress=0, enables={{objective='finish', factor=1.1}}},
    {id='shelter', name='the slipstream', value=0, progress=0, enables={{objective='finish', factor=1.05}}},
  }
end

-- Climbs and descents as runs of squares, the finish, and the groups of riders with the gaps between them.
function P.features(view)
  local t = trackOf(view)
  local function runs(kind)
    local out, open = {}, nil
    for sq=1,t.length do
      if t.terrain[sq]==kind then
        if open then open.to = sq else open = {from=sq, to=sq}; out[#out+1] = open end
      else open = nil end
    end
    return out
  end
  local squares, at = {}, {}
  for _,r in ipairs(list(view.riders)) do
    if r.pos>0 then
      if not at[r.pos] then at[r.pos] = {}; squares[#squares+1] = r.pos end
      local ids = at[r.pos]
      ids[#ids+1] = r.id
    end
  end
  table.sort(squares, function(a, b) return a>b end)
  local groups = {}
  for _,sq in ipairs(squares) do
    local g = groups[#groups]
    if g and g.last==sq+1 then g.last = sq else g = {first=sq, last=sq, riders={}}; groups[#groups+1] = g end
    for _,id in ipairs(at[sq]) do g.riders[#g.riders+1] = id end
  end
  local gaps = {}
  for i=1,#groups-1 do gaps[i] = {ahead=i, behind=i+1, squares=groups[i].last-groups[i+1].first-1} end
  return {climbs=runs('ascent'), descents=runs('descent'), finish=t.finishLine, groups=groups, gaps=gaps}
end

-- Rounds left: the squares to the line over the cards a rider has left, for the seat's nearer rider.
function P.clock(view, mem)
  local left = INF
  for _,p in ipairs(piecesOf(view, mem)) do
    local avg = mean(cardsOf(p.cards))
    if avg>0 then left = math.min(left, math.ceil(p.toCross/avg)) end
  end
  if left==INF then left = nil end
  return {now=view.round or 1, left=left}
end

-- The preview: where a card takes a rider ----------------------------------------------------------------------------------
-- An engine state for the position in the view, with empty decks (the rules engine moves riders from it).
local function engineState(view, track)
  local s = {track=track or trackOf(view), riders={}, decks={}, committed={}, hands={}, phase='energy', round=view.round or 1,
    revision=1}
  for _,id in ipairs(FR.riderIds) do
    local r = riderOf(view, id) or {pos=0, lane=0}
    s.riders[id] = {team=team(id), kind=kindOf(id), pos=r.pos, lane=r.lane}
    s.decks[id] = {draw={}, recycled={}, played=0, exhausted=0}
  end
  return s
end

-- Where the card would take the rider if every other rider stood still, worked out by the rules engine itself: the
-- move after climbs and descents, the landing square and lane, squares lost to full squares, whether it crosses (and
-- how far past the line), the square after the slipstream and how many squares it gained, and whether it would end
-- with an empty square in front (an exhaustion card). Riders still to move this round can change all of it; it is
-- the floor's look ahead, not a forecast.
function P.preview(view, riderId, card)
  local s = engineState(view)
  local r = s.riders[riderId]
  if not r or r.pos<=0 then return nil end
  local from = r.pos
  local move = FR.effectiveMove(s.track, from, card)
  s.committed = {[riderId]=card}
  FR.resolveRound(s)
  local m = s.lastRound.moves[1]
  local land = m and m.to or from
  local out = {card=card, from=from, move=move, land=land, lane=m and m.lane or r.lane, blocked=from+move-land,
    capped=move<card, raised=move>card, crosses=s.phase=='finished' and s.riders[riderId].pos>s.track.finishLine,
    past=math.max(0, land-s.track.finishLine), final=s.riders[riderId].pos, slip=0, exhausted=false}
  if not out.crosses then
    out.slip = out.final-land
    for _,id in ipairs(s.lastRound.exhausted or {}) do if id==riderId then out.exhausted = true end end
  end
  return out
end

-- The energy schedule --------------------------------------------------------------------------------------------------
-- One rider's schedule from the cards it has left (counts): it holds back its top value for the run-in, and starts the
-- run-in once the squares to cross are no more than what those cards cover plus role.alpha squares a card (a held card
-- isn't always in hand when it is wanted). role.alpha = math.huge plays the top card every round (a breakaway); role.hold
-- = false holds nothing back. Once started, a run-in stays started (sprinting).
function P.schedule(cards, squaresToCross, role, sprinting)
  role = role or {}
  local top = nil
  for v,k in pairs(cards or {}) do if k>0 and v>FR.EXHAUSTION and (top==nil or v>top) then top = v end end
  local out = {hold=99, held=0, heldSum=0, runIn=0, alpha=role.alpha or 3, follow=role.follow==true, task=role.task}
  if top and top>=5 and role.hold~=false then
    out.hold, out.held = top, cards[top]
    out.heldSum = top*cards[top]
  end
  if out.alpha==INF then out.runIn = INF
  else out.runIn = math.floor(out.heldSum+out.alpha*out.held+0.5) end
  out.sprint = sprinting==true or (squaresToCross~=nil and squaresToCross<=out.runIn)
  return out
end

-- The templates: an energy schedule for each rider. The roles' alpha values set how early each rider spends its top
-- cards; follow makes the rider decided second choose a card that keeps it behind its teammate.
P.TEMPLATES = {
  {id='sit', name='sit in and sprint', roles={R={alpha=3, task='work'}, S={alpha=3, task='work'}}},
  {id='protect', name='protect the Sprinteur', roles={R={alpha=6, task='escort'}, S={alpha=2, follow=true, task='work'}}},
  {id='breakaway', name='breakaway', roles={R={alpha=INF, task='work'}, S={alpha=3, follow=true, task='work'}}},
}
-- The opponent model's schedule for each of the other team's riders: sit in and sprint, from their cards left.
local OPPONENT = {alpha=3}

-- Rollouts -----------------------------------------------------------------------------------------------------------------
-- A lean copy of the rules engine's round (FR.resolveRound) on plain arrays, for speed: in Fengari the engine's own
-- round takes about 0.35 ms, so a rollout to the line would take about 5 ms. Riders are numbered as FR.riderIds; pos
-- and lane are changed in place; cards holds each rider's card (or nil); exhausted is filled with true for each rider
-- that ends with an empty square in front. Returns the index of the winning rider when someone crosses, else nil.
-- test/fr-strategy.lua checks it against FR.resolveRound on thousands of random rounds, climbs and descents included.
-- It allocates nothing, so it keeps its working lists here.
local ORDER_BUF, SQ_BUF, PF, PL = {}, {}, {}, {}

-- A track's moves: the card itself on a flat track, else the engine's own rule for climbs and descents.
local function moveOf(track, at, v)
  if track.flat then return v end
  return FR.effectiveMove(track, at, v)
end

local function settleAt(pos, lane, i, sq)
  local one, two = false, false
  for j=1,4 do
    if pos[j]==sq then
      if lane[j]==1 then one = true elseif lane[j]==2 then two = true end
    end
  end
  if one and two then return false end
  pos[i] = sq
  if one then lane[i] = 2 else lane[i] = 1 end
  return true
end

function P.simRound(track, pos, lane, cards, exhausted)
  if track.flat==nil then track.flat = next(track.terrain)==nil end
  local order, n = ORDER_BUF, 0
  for i=1,4 do
    local p = pos[i]
    if p>0 then
      n = n+1
      local k = n
      while k>1 and (pos[order[k-1]]<p or (pos[order[k-1]]==p and lane[order[k-1]]>lane[i])) do
        order[k] = order[k-1]; k = k-1
      end
      order[k] = i
    end
  end
  for o=1,n do
    local i = order[o]
    local v = cards[i]
    if v then
      local from = pos[i]
      local target = from+moveOf(track, from, v)
      pos[i] = -1
      local done = false
      for sq=target,from,-1 do if settleAt(pos, lane, i, sq) then done = true; break end end
      if not done then settleAt(pos, lane, i, from) end
    end
  end
  local finish = track.finishLine
  local lead = nil
  for i=1,4 do
    if pos[i]>finish and (lead==nil or pos[i]>pos[lead] or (pos[i]==pos[lead] and lane[i]<lane[lead])) then lead = i end
  end
  if lead then return lead end
  -- Slipstream: packs of consecutive squares, from the back; a gap of exactly one square pulls the pack behind up.
  local sq, m = SQ_BUF, 0
  for i=1,4 do
    local p = pos[i]
    if p>0 then
      local seen = false
      for k=1,m do if sq[k]==p then seen = true end end
      if not seen then
        m = m+1
        local k = m
        while k>1 and sq[k-1]>p do sq[k] = sq[k-1]; k = k-1 end
        sq[k] = p
      end
    end
  end
  local pf, pl, packs = PF, PL, 0
  for k=1,m do
    if packs>0 and sq[k]==pl[packs]+1 then pl[packs] = sq[k]
    else packs = packs+1; pf[packs], pl[packs] = sq[k], sq[k] end
  end
  local terrain = track.terrain
  local k = 1
  while k<packs do
    local merge = pf[k+1]-pl[k]==2
    if merge and not track.flat then
      for s=pf[k],pl[k] do if terrain[s]=='ascent' then merge = false end end
      for s=pf[k+1],pl[k+1] do if terrain[s]=='ascent' then merge = false end end
    end
    if merge then
      local a, b = pf[k], pl[k]
      for i=1,4 do if pos[i]>=a and pos[i]<=b then pos[i] = pos[i]+1 end end
      pf[k+1] = a+1
      for j=k,packs-1 do pf[j], pl[j] = pf[j+1], pl[j+1] end
      packs = packs-1
    else k = k+1 end
  end
  for i=1,4 do
    local p = pos[i]
    local tired = false
    if p>0 then
      tired = true
      for j=1,4 do if pos[j]==p+1 then tired = false end end
    end
    exhausted[i] = tired
  end
  return nil
end

local IDX = {}
for i,id in ipairs(FR.riderIds) do IDX[id] = i end
local TEAMS = {}
for i,id in ipairs(FR.riderIds) do TEAMS[i] = team(id) end
local PARTNER = {}
for i,id in ipairs(FR.riderIds) do PARTNER[i] = IDX[team(id)..'-'..(kindOf(id)=='R' and 'S' or 'R')] end
-- The seat's riders decide first, Rouleur then Sprinteur, so the Sprinteur can follow; then the other team's.
local ORDER = {IDX['buddy-R'], IDX['buddy-S'], IDX['human-R'], IDX['human-S']}

-- The choice a schedule makes from a hand of n cards: the top card once it crosses the line or the run-in has started;
-- before that, the highest card it doesn't hold back, and a follower picks the one that lands nearest behind its
-- teammate. Returns the card's place in the hand.
local function pick(track, at, hand, n, sc, partnerAt)
  local need = track.finishLine+1-at
  local top, low = 1, 1
  for i=2,n do
    if hand[i]>hand[top] then top = i end
    if hand[i]<hand[low] then low = i end
  end
  if hand[top]>=need or sc.sprint or need<=sc.runIn then return top end
  local best, bestGap = nil, nil
  local hold = sc.hold
  for i=1,n do
    local v = hand[i]
    if v<hold then
      if sc.follow and partnerAt then
        local gap = partnerAt-1-(at+moveOf(track, at, v))
        if gap<0 then gap = 100-gap end
        if best==nil or gap<bestGap or (gap==bestGap and v>hand[best]) then best, bestGap = i, gap end
      elseif best==nil or v>hand[best] then best = i end
    end
  end
  return best or low
end

-- Draws up to four into hand (a reused list) as FR.draw does: the recycled pile is shuffled in when the draw pile is
-- empty, and a rider with no cards at all gets an exhaustion card. Returns how many were drawn.
local function drawFour(d, nextf, hand)
  local n = 0
  while n<4 do
    local left = d.n
    if left==0 then
      local r = d.recycled
      if #r==0 then break end
      shuffle(r, nextf)
      d.draw, d.recycled, d.n = r, d.draw, #r
      left = d.n
    end
    n = n+1
    hand[n] = d.draw[left]; d.draw[left] = nil; d.n = left-1
  end
  if n==0 then n = 1; hand[1] = FR.EXHAUSTION end
  return n
end

-- Everything one decision's rollouts share: the position, the seat's decks, the other team's unseen cards and the
-- schedules. hand is the hand on offer, for rider handFor (or none).
local function prepare(view, mem)
  local ctx = {view=view, track=trackOf(view), own={}, opp={}, committed={}, pos={}, lane={}}
  ctx.track.flat = next(ctx.track.terrain)==nil
  for _,kind in ipairs(KINDS) do
    local d = ownDeck(view, mem, kind)
    ctx.own[kind] = d
    if d.committed then ctx.committed[IDX['buddy-'..kind]] = d.committed end
    ctx.opp[kind] = cardsOf(unseen(mem, 'human-'..kind))
  end
  for i,id in ipairs(FR.riderIds) do
    local r = riderOf(view, id) or {pos=0, lane=0}
    ctx.pos[i], ctx.lane[i] = r.pos, r.lane
  end
  local hand = view.you and view.you.hand or nil
  if hand and hand.rider then ctx.handFor, ctx.hand = IDX['buddy-'..hand.rider], copy(hand.cards) end
  return ctx
end

local function schedulesFor(ctx, mem, tpl)
  local sc = {}
  for _,kind in ipairs(KINDS) do
    local id = 'buddy-'..kind
    sc[IDX[id]] = P.schedule(ctx.own[kind].left, toCross(ctx.view, id), tpl.roles[kind], mem.sprint[kind])
    local oid = 'human-'..kind
    sc[IDX[oid]] = P.schedule(counts(ctx.opp[kind]), toCross(ctx.view, oid), OPPONENT, false)
  end
  return sc
end

-- One rollout to the end of the race: the seat's riders follow their schedules, the other team's follow the opponent
-- model, every unknown card is shuffled from what may be known about it, and choice (if any) is played for the rider
-- whose hand is on offer. Returns 1 if the seat's team wins, 0 if not (a half if the cap is reached level), and the
-- rounds played.
local HANDS = {{}, {}, {}, {}}
local function rollout(ctx, sc, seed, choice, cap)
  local track = ctx.track
  local pos, lane = copy(ctx.pos), copy(ctx.lane)
  local decks, gens = {}, {}
  for i=1,4 do
    local nextf = generator(seed+i*104729)
    gens[i] = nextf
    local kind = kindOf(FR.riderIds[i])
    local d = nil
    if TEAMS[i]=='buddy' then d = {draw=copy(ctx.own[kind].draw), recycled=copy(ctx.own[kind].recycled)}
    else d = {draw=copy(ctx.opp[kind]), recycled={}} end
    shuffle(d.draw, nextf)
    d.n = #d.draw
    decks[i] = d
  end
  local cards, landing, exhausted = {}, {}, {}
  for i,v in pairs(ctx.committed) do cards[i] = v end
  local first = true
  local rounds = 0
  local winner = nil
  while rounds<cap do
    rounds = rounds+1
    for o=1,4 do
      local i = ORDER[o]
      if cards[i] then
        landing[i] = pos[i]+moveOf(track, pos[i], cards[i])
      else
        local d = decks[i]
        local hand, n = HANDS[o], 0
        if first and i==ctx.handFor then
          n = #ctx.hand
          for j=1,n do hand[j] = ctx.hand[j] end
        else
          n = drawFour(d, gens[i], hand)
        end
        local k = nil
        if first and i==ctx.handFor and choice then
          for j=1,n do if hand[j]==choice then k = j; break end end
        end
        local p = PARTNER[i]
        k = k or pick(track, pos[i], hand, n, sc[i], cards[p] and landing[p] or nil)
        local v = hand[k]
        local r = d.recycled
        for j=1,n do if j~=k then r[#r+1] = hand[j] end end
        cards[i] = v
        landing[i] = pos[i]+moveOf(track, pos[i], v)
      end
    end
    first = false
    winner = P.simRound(track, pos, lane, cards, exhausted)
    if winner then break end
    for i=1,4 do
      cards[i] = nil
      if exhausted[i] then local r = decks[i].recycled; r[#r+1] = FR.EXHAUSTION end
    end
  end
  if winner then return (TEAMS[winner]=='buddy') and 1 or 0, rounds end
  local best = {buddy=0, human=0}
  for i=1,4 do if pos[i]>best[TEAMS[i]] then best[TEAMS[i]] = pos[i] end end
  if best.buddy>best.human then return 1, rounds elseif best.buddy==best.human then return 0.5, rounds end
  return 0, rounds
end

local function seedOf(view, tag)
  local parts = {tostring(view.matchId), tostring(view.round), tag}
  for _,id in ipairs(FR.riderIds) do local r = riderOf(view, id) or {pos=0, lane=0} parts[#parts+1] = r.pos..'.'..r.lane end
  local hand = view.you and view.you.hand or nil
  if hand then parts[#parts+1] = tostring(hand.rider)..table.concat(list(hand.cards), ',') end
  for _,kind in ipairs(KINDS) do
    local c = view.you and view.you.committed and view.you.committed[kind]
    parts[#parts+1] = tostring(c)
  end
  return hash(table.concat(parts, '|'))
end

-- The chance of winning with these schedules (and this card for the hand on offer), over the same worlds.
local function chanceOf(ctx, sc, choice, set, seed)
  local wins, rounds = 0, 0
  for w=1,set.worlds do
    local won, n = rollout(ctx, sc, seed+w*7919, choice, set.cap)
    wins, rounds = wins+won, rounds+n
  end
  return wins/set.worlds, rounds/set.worlds
end

-- The adapter -----------------------------------------------------------------------------------------------------------
function P.adapter(mem)
  local A = {}
  function A.pieces(view) return piecesOf(view, mem) end
  function A.objectives(view) return objectivesOf(view) end
  function A.features(view) return P.features(view) end
  function A.clock(view) return P.clock(view, mem) end
  A.templates = P.TEMPLATES
  -- The intent's term for one card: its chance from the rollouts, and a bonus if it is the card the energy schedule
  -- picks. option = {card=, chance=, scheduled=}.
  function A.steer(intent, option, score)
    local set = mem.settings or P.DEFAULTS
    local term = set.weight*(option.chance or 0)
    if option.scheduled then term = term+set.schedule*(intent.weight or 0) end
    return term
  end
  function A.observe(fact) mem.facts[#mem.facts+1] = fact end
  function A.explain(plan, situation) return {unknown={"the other team's hand and deck order"}} end
  return A
end

-- Planning -------------------------------------------------------------------------------------------------------------
local BECAUSE = {work='best', escort='support'}

local function buildPlan(tpl, sit, sc, chance, rounds, ctx)
  local plan = {id=tpl.id, name=tpl.name, goal='finish', steps={'finish'}, assign={}, tasks={}, order={'buddy-R', 'buddy-S'},
    horizon=sit.clock.left, score=100*chance, risk=0, fixed={}, schedule={}}
  plan.expect = {finish=rounds, chance=chance, steps={finish=rounds}}
  for _,kind in ipairs(KINDS) do
    local id = 'buddy-'..kind
    local role = tpl.roles[kind]
    local task, target = role.task or 'work', 'finish'
    if task=='escort' then target = 'buddy-S' end
    plan.assign[id] = {task=task, target=target}
    plan.tasks[#plan.tasks+1] = {piece=id, task=task, target=target, because=BECAUSE[task] or 'helps'}
    local s = sc[IDX[id]]
    plan.schedule[kind] = {hold=s.hold, held=s.held, runIn=s.runIn, sprint=s.sprint, follow=s.follow, alpha=s.alpha,
      toCross=toCross(ctx.view, id)}
  end
  local parts = {goal={id='finish', name='first across the line', value=1},
    steps={{id='finish', name='first across the line', task='work', finish=rounds, enables={}}}, who={},
    clock={left=sit.clock.left, need=rounds, chance=chance}, template={id=tpl.id, name=tpl.name}, schedule={},
    unknown={"the other team's hand and deck order"}}
  parts.step = parts.steps[1]
  for k,t in ipairs(plan.tasks) do
    local kind = kindOf(t.piece)
    parts.who[k] = {piece=t.piece, name=NAMES[kind], task=t.task, target=t.target,
      targetName=(t.target=='finish') and 'first across the line' or NAMES[kindOf(t.target)], because=t.because}
    local s = plan.schedule[kind]
    parts.schedule[k] = {rider=kind, name=NAMES[kind], task=t.task, hold=s.hold, held=s.held, runIn=s.runIn,
      sprint=s.sprint, follow=s.follow, behind=s.follow and NAMES[kind=='S' and 'R' or 'S'] or nil, toCross=s.toCross}
  end
  plan.why = parts
  return plan
end

-- The plan for this round: every template scored by rollouts from what the seat may know, and the best kept, unless
-- the current plan is within switchMargin of it. Re-planned once a round, after the reveal; a plan already made this
-- round is returned as it is.
function P.plan(view, mem, settings)
  local set = settings or mem.settings or P.DEFAULTS
  mem.settings = set
  P.observe(mem, view)
  if mem.plan and mem.planRound==view.round then return mem.plan end
  local adapter = P.adapter(mem)
  local sit = StrategyCore.situation(adapter, view)
  local ctx = prepare(view, mem)
  local seed = seedOf(view, 'plan')
  local scored = {}
  for k,tpl in ipairs(P.TEMPLATES) do
    local sc = schedulesFor(ctx, mem, tpl)
    local chance, rounds = chanceOf(ctx, sc, nil, set, seed)
    scored[#scored+1] = buildPlan(tpl, sit, sc, chance, rounds, ctx)
    scored[#scored].rank = k
  end
  table.sort(scored, function(a, b) if a.score~=b.score then return a.score>b.score end return a.rank<b.rank end)
  local best = scored[1]
  local current = mem.plan
  local chosen, why = best, 'new'
  if current then
    local kept = nil
    for _,p in ipairs(scored) do if p.id==current.id then kept = p end end
    if kept and kept.id~=best.id and best.score<=kept.score+set.switchMargin*math.max(kept.score, 1) then
      chosen, why = kept, 'kept'
    elseif kept and kept.id==best.id then why = 'kept'
    else why = 'better' end
    chosen.madeAt = (current.madeAt or 0)+((chosen.id==current.id) and 0 or 1)
  else
    chosen.madeAt = 1
  end
  for _,p in ipairs(scored) do p.rank = nil end
  chosen.decided = why
  chosen.others = {}
  for _,p in ipairs(scored) do if p~=chosen then chosen.others[#chosen.others+1] = {id=p.id, chance=p.expect.chance} end end
  -- A run-in once started stays started.
  for _,kind in ipairs(KINDS) do if chosen.schedule[kind].sprint then mem.sprint[kind] = true end end
  mem.plan, mem.planRound = chosen, view.round
  return chosen
end

-- The advice for the hand on offer: each distinct card's chance with the plan's schedules for the rest of the race, its
-- preview, whether the schedule would pick it, and its steer term (StrategyCore.steer with the rider's intent).
function P.advise(view, mem, settings)
  local plan = P.plan(view, mem, settings)
  local set = mem.settings
  local out = {plan=plan, cards={}, intents=StrategyCore.intents(plan)}
  local hand = view.you and view.you.hand or nil
  if not hand or #list(hand.cards)==0 then return out end
  local id = 'buddy-'..hand.rider
  local ctx = prepare(view, mem)
  local tpl = nil
  for _,t in ipairs(P.TEMPLATES) do if t.id==plan.id then tpl = t end end
  local sc = schedulesFor(ctx, mem, tpl)
  -- The card the schedule itself would pick, on the real position.
  local i = IDX[id]
  local partner = PARTNER[i]
  local partnerAt = nil
  if ctx.committed[partner] then
    partnerAt = ctx.pos[partner]+FR.effectiveMove(ctx.track, ctx.pos[partner], ctx.committed[partner])
  end
  local offered = copy(hand.cards)
  local scheduled = offered[pick(ctx.track, ctx.pos[i], offered, #offered, sc[i], partnerAt)]
  local seed = seedOf(view, 'card')
  local adapter = P.adapter(mem)
  local seen = {}
  for _,v in ipairs(hand.cards) do
    if not seen[v] then
      seen[v] = true
      local chance = chanceOf(ctx, sc, v, set, seed)
      local option = {card=v, chance=chance, scheduled=(v==scheduled)}
      option.term = StrategyCore.steer(adapter, out.intents, id, option, 0)
      option.preview = P.preview(view, id, v)
      out.cards[#out.cards+1] = option
    end
  end
  table.sort(out.cards, function(a, b) return a.card<b.card end)
  out.scheduled = scheduled
  return out
end

-- Words -----------------------------------------------------------------------------------------------------------------
local function pct(x) return tostring(math.floor(100*x+0.5))..'%' end
function P.lines(plan)
  local out = {}
  if type(plan)~='table' or type(plan.why)~='table' then return out end
  local w = plan.why
  out[#out+1] = 'Plan: '..w.template.name..' ('..pct(w.clock.chance or 0)..' to win).'
  for _,s in ipairs(w.schedule or {}) do
    local line = nil
    if s.runIn==INF then line = s.name..' goes clear now, playing its biggest cards'
    elseif s.sprint then line = s.name..' sprints now'
    elseif s.task=='escort' then line = s.name..' sets the pace until '..s.runIn..' out'
    elseif s.behind then line = s.name..' sits in behind the '..s.behind..' until '..s.runIn..' out'
    else line = s.name..' sits in until '..s.runIn..' out' end
    if s.held>0 and not s.sprint and s.runIn~=INF then line = line..', holding its '..s.hold..'s' end
    out[#out+1] = line..'.'
  end
  return out
end

-- For the Node side (src/fr-strategy.js) -----------------------------------------------------------------------------
-- The advice as JSON text, from the view as JSON text (Workshop.json must be loaded). A run-in of math.huge (play the
-- biggest card every round) is written as null, since JSON can't hold it.
local function finite(x) if x==INF or x==-INF or x~=x then return nil end return x end
function P.adviseJson(mem, viewJson, settingsJson)
  local J = Workshop.json
  local set = nil
  if settingsJson then
    local why = nil
    set, why = P.settings(J.decode(settingsJson))
    if not set then error(why) end
  end
  local a = P.advise(J.decode(viewJson), mem, set)
  local plan = a.plan
  local schedule = {}
  for _,kind in ipairs(KINDS) do
    local s = plan.schedule[kind]
    schedule[kind] = {hold=s.hold, held=s.held, runIn=finite(s.runIn), sprint=s.sprint, follow=s.follow, toCross=s.toCross}
  end
  local cards = J.array({})
  for i,c in ipairs(a.cards) do
    local p = c.preview or {}
    cards[i] = {card=c.card, chance=c.chance, term=c.term, scheduled=c.scheduled,
      preview={move=p.move, land=p.land, final=p.final, slip=p.slip, blocked=p.blocked, crosses=p.crosses, past=p.past,
        exhausted=p.exhausted, capped=p.capped, raised=p.raised}}
  end
  local others = J.array({})
  for i,o in ipairs(plan.others or {}) do others[i] = {id=o.id, chance=o.chance} end
  local lines = J.array({})
  for i,l in ipairs(P.lines(plan)) do lines[i] = l end
  return J.encode({plan={id=plan.id, name=plan.name, chance=plan.expect.chance, rounds=finite(plan.expect.finish),
    madeAt=plan.madeAt, decided=plan.decided, round=mem.planRound, schedule=schedule, others=others, lines=lines},
    cards=cards, scheduled=a.scheduled, partial=mem.partial})
end

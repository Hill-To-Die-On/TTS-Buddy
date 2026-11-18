-- Horrified's strategy adapter (docs/strategy.md, sections 1.4 and 10, phase S10): the team plan for every Hero, built
-- on the shared core (tts/strategy/core.lua, StrategyCore). Pure Lua 5.2, no Tabletop Simulator calls and no random
-- numbers: the same position always gives the same plan. Needs HorrifiedData (data.lua) and StrategyCore loaded first.
--
-- Everything in Horrified is public and every seat is a teammate, so one plan covers every Hero and Buddy proposes it
-- to the people at the table. It never chooses a move: it gives the rules-based player (src/horrified.js, the floor)
-- an intent per Hero (which Monster's task or defeat, or the Villagers; which Item colours to gather) and the Monster
-- deck's threat table, which the floor reads to steer the scores it already computes.
--
-- The digest it reads (built by src/horrified-strategy.js from a validated seat view, so it holds only public facts):
--   {round=, terror=, terrorMax=, cardsLeft=, discard={card ids}, frenzy=, turn=seat colour,
--    heroes={{seat=, hero=, space=, items={{colour=, strength=}}, cure=, person=}},
--    monsters={{name=, space=, defeated=}}, villagers={{name=, space=}}, itemsAt={space={{colour=, strength=}}},
--    coffins={spaces}, tablet={spot={n=, up=}}, boat=, boatLength=, cureSpots={strength or false}, evidence={place=true},
--    humanity={frankenstein=, bride=}}
--
-- The calls.
--   HorrifiedStrategy.adapter(settings)       -> the StrategyCore adapter (pieces, objectives, clock, rate, templates,
--                                               steer, explain) over a digest.
--   HorrifiedStrategy.threat(digest)          -> {strikes={monster={{p=, move=, dice=}}}, perMonster={monster=terror},
--                                               total=}: each Monster's chance to strike in the next Monster Phase
--                                               (from the cards not yet drawn) and the Terror it is expected to add
--                                               from where the Heroes and Villagers stand.
--   HorrifiedStrategy.planner(settings)       -> a planner that keeps the team plan between turns.
--   HorrifiedStrategy.update(planner, digest, stated) -> {plan=, intents={seat={...}}, threat=, line=, why=, ms=}.
--                                               stated is {seat={monster=}} (a person's stated intent; monster=nil
--                                               frees it). A person's Hero seen walking towards the same Monster's
--                                               work for two turns counts as an observed intent.
--   HorrifiedStrategy.line(plan, seat, digest) -> "I take Dracula; Blue, you take the Creature."
HorrifiedStrategy = HorrifiedStrategy or {}
local HS = HorrifiedStrategy
local INF = math.huge

HS.DEFAULTS = {
  defeatValue = 100,  -- what defeating a Monster is worth in the plan's score
  winValue = 100,     -- and defeating the last one, the win, on top
  villagerValue = 30, -- each Terror point the Villagers would otherwise be expected to add over the plan
  terrorValue = 0,    -- each expected point of Terror a Hero is exposed to, per round, on a task (0: the core would
                      -- park Heroes where nothing happens; the floor's threat term weighs danger action by action)
  waterTravel = 2,    -- turns added to reach the Creature while he is in water
  drawCost = 4,       -- actions to find an Item of a colour none of which is on the board
  terrorPerCard = 0.3, -- the Terror a Monster card is expected to add before the game shows its own rate
  terrorPrior = 6,    -- how many cards that expectation counts for against the game's own
}
HS.CORE = {horizon = 12, switchMargin = 0.3, passes = 12}

local MONSTER_NAMES = {
  dracula='Dracula', mummy='the Mummy', frankenstein='Frankenstein', bride='the Bride', creature='the Creature',
  wolfman='the Wolf Man', invisibleman='the Invisible Man',
}
HS.MONSTER_NAMES = MONSTER_NAMES
local HERO_NAMES = {
  archaeologist='Archaeologist', courier='Courier', explorer='Explorer', inspector='Inspector', mayor='Mayor',
  professor='Professor', scientist='Scientist',
}

local function data() return HorrifiedData end
local function list(v) if type(v)=='table' then return v end return {} end

-- The board -------------------------------------------------------------------------------------------------------------
local graphs = nil
local function graph(water)
  if not graphs then
    local land, all = {}, {}
    for name, sp in pairs(data().board.spaces) do
      all[name] = {}
      if sp.kind~='water' then land[name] = {} end
    end
    for _,p in ipairs(data().board.paths) do
      local a, b = p[1], p[2]
      if land[a] and land[b] then table.insert(land[a], b); table.insert(land[b], a) end
      table.insert(all[a], b); table.insert(all[b], a)
    end
    for _,p in ipairs(data().board.waterPaths or {}) do
      table.insert(all[p[1]], p[2]); table.insert(all[p[2]], p[1])
    end
    for _,g in ipairs({land, all}) do for _,n in pairs(g) do table.sort(n) end end
    graphs = {land=land, all=all, dist={land={}, all={}}}
  end
  return water and graphs.all or graphs.land, water and graphs.dist.all or graphs.dist.land
end
-- Path distances from a space (land only, or with water for the Creature); unreachable spaces are missing.
function HS.distances(from, water)
  local g, cache = graph(water)
  if not from or not g[from] then return {} end
  local d = cache[from]
  if d then return d end
  d = {[from]=0}
  local queue, head = {from}, 1
  while queue[head] do
    local at = queue[head]; head = head+1
    for _,n in ipairs(g[at]) do if d[n]==nil then d[n] = d[at]+1; queue[#queue+1] = n end end
  end
  cache[from] = d
  return d
end
local function dist(a, b)
  if a==nil or b==nil then return INF end
  return HS.distances(a, false)[b] or INF
end
local function isWater(space) local sp = data().board.spaces[space or ''] return sp~=nil and sp.kind=='water' end

-- The Monster deck's threat -------------------------------------------------------------------------------------------
local function inGame(digest, name)
  for _,m in ipairs(list(digest.monsters)) do if m.name==name and not m.defeated and m.space then return m end end
  return nil
end
local function nextFrenzy(digest)
  -- The Frenzy marker passes to the next higher Frenzy Order still in the game, wrapping round (never the Bride).
  local cur = digest.frenzy and data().monsters[digest.frenzy] and data().monsters[digest.frenzy].order or 0
  local best, low = nil, nil
  for _,m in ipairs(list(digest.monsters)) do
    local info = data().monsters[m.name]
    if not m.defeated and info and not info.neverFrenzied then
      if info.order>cur and (best==nil or info.order<data().monsters[best].order) then best = m.name end
      if low==nil or info.order<data().monsters[low].order then low = m.name end
    end
  end
  return best or low
end

-- Each Monster's strikes in the next Monster Phase: one entry per card that would make it strike, with that card's
-- chance (the cards not yet drawn are equally likely), its move and its dice. The Fire symbol is the Frenzied Monster
-- (after a Frenzy card has passed the marker), so a Monster can strike twice on one card.
function HS.strikes(digest)
  local drawn = {}
  for _,id in ipairs(list(digest.discard)) do drawn[id] = true end
  local cards = {}
  for id, card in pairs(data().monsterCards) do if not drawn[id] then cards[#cards+1] = id end end
  table.sort(cards)
  local n = #cards
  local out = {}
  if n==0 then return out end
  local passed = nextFrenzy(digest)
  for _,id in ipairs(cards) do
    local card = data().monsterCards[id]
    local frenzied = digest.frenzy
    if card.event=='frenzy-and-walk' then frenzied = passed end
    for _,who in ipairs(card.strike) do
      local name = who
      if who=='frenzy' then name = frenzied end
      if name and inGame(digest, name) then
        local e = out[name] or {}
        out[name] = e
        local found = nil
        for _,x in ipairs(e) do if x.move==card.move and x.dice==card.dice then found = x end end
        if found then found.p = found.p+1/n else e[#e+1] = {p=1/n, move=card.move, dice=card.dice} end
      end
    end
  end
  for _,e in pairs(out) do table.sort(e, function(a, b) if a.move~=b.move then return a.move<b.move end return a.dice<b.dice end) end
  return out
end

-- The chance that more than k of d dice show a hit (3 faces of 6; the Wolf Man's Power also hits, 4 of 6).
local function binomialAbove(d, k, q)
  local total = 0
  for h=k+1,d do
    local c = 1
    for j=1,h do c = c*(d-h+j)/j end
    total = total+c*q^h*(1-q)^(d-h)
  end
  return total
end
HS.binomialAbove = binomialAbove

-- Who a Monster at space would go for: the nearest people (a Hero before a Villager at equal distance) and how far.
local function nearest(name, space, people)
  local d = HS.distances(space, name=='creature')
  local best, heroes, villagers = nil, {}, {}
  for _,p in ipairs(people) do
    local x = d[p.space]
    if x then
      if best==nil or x<best then best, heroes, villagers = x, {}, {} end
      if x==best then if p.hero then heroes[#heroes+1] = p else villagers[#villagers+1] = p end end
    end
  end
  return best, heroes, villagers
end

-- The Terror a strike adds, given where people stand. A Monster attacks only if it reaches someone this strike; a Hero
-- is chosen before a Villager, and of Heroes the one with most Items (the table asks; Buddy offers the best blocker).
-- A Hero is defeated by more hits than Items held; a Villager by any hit.
local function strikeTerror(name, space, people, move, dice)
  local d, heroes, villagers = nearest(name, space, people)
  if d==nil or d>move then return 0 end
  local q = 0.5
  if name=='wolfman' then q = 4/6 end
  if #heroes>0 then
    local best = heroes[1]
    for _,h in ipairs(heroes) do if h.items>best.items then best = h end end
    return binomialAbove(dice, best.items, q)
  end
  return 1-(1-0.5)^dice
end
HS.strikeTerror = strikeTerror

local function peopleOf(digest)
  local out = {}
  for _,h in ipairs(list(digest.heroes)) do
    if h.space then out[#out+1] = {hero=h.seat, space=h.space, items=#list(h.items)} end
  end
  for _,v in ipairs(list(digest.villagers)) do out[#out+1] = {villager=v.name, space=v.space} end
  return out
end

function HS.threat(digest, people)
  local strikes = HS.strikes(digest)
  people = people or peopleOf(digest)
  local per, total = {}, 0
  for name, entries in pairs(strikes) do
    local m = inGame(digest, name)
    local t = 0
    for _,e in ipairs(entries) do t = t+e.p*strikeTerror(name, m.space, people, e.move, e.dice) end
    per[name] = t
    total = total+t
  end
  return {strikes=strikes, perMonster=per, total=total}
end

-- What a Hero standing at a space with its Items would expect from the Monsters, ignoring everyone else.
local function exposure(digest, strikes, space, items)
  local t = 0
  for name, entries in pairs(strikes) do
    local m = inGame(digest, name)
    local d = HS.distances(m.space, name=='creature')[space]
    if d then
      for _,e in ipairs(entries) do
        if d<=e.move then t = t+e.p*binomialAbove(e.dice, items, name=='wolfman' and 4/6 or 0.5) end
      end
    end
  end
  return t
end

-- Items --------------------------------------------------------------------------------------------------------------
local function heroInfo(h) return data().heroes[h.hero] or {actions=4} end
local function strengthOf(h, item)
  local s = item.strength or 2
  if heroInfo(h).passive=='plus-one' then s = s+1 end
  return s
end
local function held(h, colour)
  local s, n = 0, 0
  for _,it in ipairs(list(h.items)) do if colour==nil or it.colour==colour then s, n = s+strengthOf(h, it), n+1 end end
  return s, n
end
-- Actions to gather what is still missing near a place: Items of the colour on the board, nearest first, each one a
-- pickup plus the walk there and back; beyond what the board shows, drawCost actions an Item. mode 'count' counts
-- Items (any strength), 'strength' adds strengths. filter(item) limits which Items serve (the Wolf Man's 1 to 3).
local function gather(digest, h, place, colour, need, mode, filter, set)
  if need<=0 then return 0 end
  local found = {}
  for space, items in pairs(digest.itemsAt or {}) do
    local d = dist(space, place)
    if d<INF then
      for _,it in ipairs(items) do
        if (colour==nil or it.colour==colour) and (not filter or filter(it)) then found[#found+1] = {d=d, s=strengthOf(h, it)} end
      end
    end
  end
  table.sort(found, function(a, b) if a.d~=b.d then return a.d<b.d end return a.s>b.s end)
  local cost, got = 0, 0
  for _,f in ipairs(found) do
    if got>=need then break end
    cost = cost+1+math.min(2*f.d, 6)
    if mode=='count' then got = got+1 else got = got+f.s end
  end
  if got<need then
    local per = 1
    if mode~='count' then per = 3 end
    cost = cost+set.drawCost*math.ceil((need-got)/per)
  end
  return cost
end

-- The Mummy's tablet: moves still needed, estimated from the scarabs off their own spot (a start of six takes 11 to 15)
-- and the ones face down.
local function tabletMoves(tablet)
  local off, down = 0, 0
  for k=1,6 do
    local sc = tablet and tablet[tostring(k)]
    if not sc or sc.n~=k then off = off+1 end
    if sc and not sc.up then down = down+1 end
  end
  if tablet and tablet.centre and not tablet.centre.up then down = down+1 end
  if off==0 and down==0 then return 0 end
  return math.ceil(2.2*off)+down
end
HS.tabletMoves = tabletMoves

-- The Creature's boat: Items still needed to reach the lair, each moving the boat to the next cross of its colour.
local function boatItems(boat)
  local path = data().boatPath
  local at, n = boat or 1, 0
  while at<#path do
    local best = at
    for _,c in ipairs({'red', 'blue', 'yellow'}) do
      for k=at+1,#path do if path[k]==c then if k>best then best = k end break end end
    end
    if best==at then break end
    at, n = best, n+1
  end
  return n
end
HS.boatItems = boatItems

-- The objectives -------------------------------------------------------------------------------------------------------
-- Each Monster in the game has its task (worth nothing alone: it enables the defeat) and its defeat; Frankenstein and
-- the Bride are one. Villagers on the board make one more objective: walking them home before a Monster gets them.
local function monsterList(digest)
  local out = {}
  for _,m in ipairs(list(digest.monsters)) do
    if not m.defeated and m.name~='bride' and m.space then out[#out+1] = m.name end
  end
  table.sort(out, function(a, b) return data().monsters[a].order<data().monsters[b].order end)
  return out
end

-- What an objective asks for: where it is worked, its progress, and the actions one Hero needs to finish it alone
-- (gathering the Items it lacks included). Read per Hero, since Items in hand and the Scientist's bonus differ.
local function demand(digest, o, h, set)
  local m = o.monster
  local mon = inGame(digest, m)
  local space = mon and mon.space
  if o.kind=='villagers' then
    local work, place, near = 0, nil, INF
    for _,v in ipairs(list(digest.villagers)) do
      local home = data().villagers[v.name]
      work = work+math.min(dist(v.space, home), 6)
      local d = dist(h.space, v.space)
      if d<near then near, place = d, v.space end
    end
    return place, work
  end
  if m=='dracula' then
    if o.kind=='task' then
      local coffins = list(digest.coffins)
      if #coffins==0 then return nil, 0 end
      local place, near = coffins[1], INF
      for _,c in ipairs(coffins) do local d = dist(h.space, c) if d<near then place, near = c, d end end
      local tour, at, left = 0, place, {}
      for _,c in ipairs(coffins) do if c~=place then left[#left+1] = c end end
      while #left>0 do
        local k, best = 1, INF
        for i,c in ipairs(left) do local d = dist(at, c) if d<best then k, best = i, d end end
        tour, at = tour+math.min(best, 8), left[k]
        table.remove(left, k)
      end
      local red = held(h, 'red')
      return place, #coffins+tour+gather(digest, h, place, 'red', 6*#coffins-red, 'strength', nil, set)
    end
    return space, 1+gather(digest, h, space, 'yellow', 6-held(h, 'yellow'), 'strength', nil, set)
  elseif m=='mummy' then
    if o.kind=='task' then
      local moves = tabletMoves(digest.tablet)
      return 'Museum', math.ceil(moves/3)+gather(digest, h, 'Museum', 'yellow', moves-held(h, 'yellow'), 'strength', nil, set)
    end
    return space, 1+gather(digest, h, space, 'red', 9-held(h, 'red'), 'strength', nil, set)
  elseif m=='frankenstein' then
    local hf = (digest.humanity or {}).frankenstein or 0
    local hb = (digest.humanity or {}).bride or 0
    local tf, tb = data().monsters.frankenstein.target, data().monsters.bride.target
    if o.kind=='task' then
      local needF, needB = math.max(0, tf-hf), math.max(0, tb-hb)
      local bride = inGame(digest, 'bride')
      local place = space
      if needF==0 and bride then place = bride.space end
      return place, math.ceil(needF/3)+math.ceil(needB/3)
        +gather(digest, h, space, 'yellow', needF-held(h, 'yellow'), 'strength', nil, set)
        +gather(digest, h, place, 'blue', needB-held(h, 'blue'), 'strength', nil, set)
    end
    local bride = inGame(digest, 'bride')
    local apart = bride and HS.distances(space, false)[bride.space] or 0
    return space, math.ceil((apart or 3)/3)+gather(digest, h, space, nil, apart or 3, 'strength', nil, set)
  elseif m=='creature' then
    if o.kind=='task' then
      local k = boatItems(digest.boat)
      local _, n = held(h, nil)
      return 'Camp', k+gather(digest, h, 'Camp', nil, k-n, 'count', nil, set)
    end
    local cost = 1
    for _,c in ipairs({'red', 'blue', 'yellow'}) do
      local _, n = held(h, c)
      cost = cost+gather(digest, h, space, c, 1-n, 'count', nil, set)
    end
    return space, cost
  elseif m=='wolfman' then
    if o.kind=='task' then
      local open = 0
      for _,s in ipairs(list(digest.cureSpots)) do if not s then open = open+1 end end
      local usable = 0
      for _,it in ipairs(list(h.items)) do if it.colour=='blue' and (it.strength or 9)<=3 then usable = usable+1 end end
      return 'Laboratory', open+gather(digest, h, 'Laboratory', 'blue', open-usable, 'count',
        function(it) return (it.strength or 9)<=3 end, set)
    end
    local cure = 0
    if not h.cure then cure = 3 end
    return space, 1+cure+gather(digest, h, space, 'red', 6-held(h, 'red'), 'strength', nil, set)
  elseif m=='invisibleman' then
    if o.kind=='task' then
      local cost = 0
      for _,place in ipairs(data().evidence) do
        if not (digest.evidence or {})[place] then
          local have = false
          for _,it in ipairs(list(h.items)) do if it.place==place then have = true end end
          if have then cost = cost+1 else cost = cost+2+math.min(2*dist(place, 'Precinct'), 8) end
        end
      end
      return 'Precinct', cost
    end
    return space, 1+gather(digest, h, space, 'red', 9-held(h, 'red'), 'strength', nil, set)
  end
  return nil, 0
end
HS.demand = demand

-- Progress of an objective, 0 to 1, from the public task pieces.
local function progress(digest, m, kind)
  if kind=='defeat' then return 0 end
  if m=='dracula' then return (4-#list(digest.coffins))/4 end
  if m=='mummy' then return 1-math.min(1, tabletMoves(digest.tablet)/14) end
  if m=='frankenstein' then
    local hf = (digest.humanity or {}).frankenstein or 0
    local hb = (digest.humanity or {}).bride or 0
    return math.min(1, (math.min(hf, 11)+math.min(hb, 8))/19)
  end
  if m=='creature' then
    local len = #data().boatPath
    return math.min(1, ((digest.boat or 1)-1)/(len-1))
  end
  if m=='wolfman' then
    local filled = 0
    for _,s in ipairs(list(digest.cureSpots)) do if s then filled = filled+1 end end
    for _,h in ipairs(list(digest.heroes)) do if h.cure then filled = 6 end end
    return filled/6
  end
  if m=='invisibleman' then
    local n = 0
    for _ in pairs(digest.evidence or {}) do n = n+1 end
    return n/5
  end
  return 0
end

-- Item colours an objective spends, most needed first (the plan's share-out of the Item economy).
local COLOURS = {
  ['dracula-task']={'red'}, ['dracula-defeat']={'yellow'}, ['mummy-task']={'yellow'}, ['mummy-defeat']={'red'},
  ['frankenstein-task']={'yellow', 'blue'}, ['frankenstein-defeat']={'yellow', 'blue'},
  ['creature-task']={'red', 'blue', 'yellow'}, ['creature-defeat']={'red', 'blue', 'yellow'},
  ['wolfman-task']={'blue'}, ['wolfman-defeat']={'red'}, ['invisibleman-task']={'red', 'blue', 'yellow'},
  ['invisibleman-defeat']={'red'}, villagers={},
}
HS.COLOURS = COLOURS

-- The adapter -------------------------------------------------------------------------------------------------------
function HS.adapter(settings)
  local set = {}
  for k,v in pairs(HS.DEFAULTS) do set[k] = v end
  for k,v in pairs(settings or {}) do if HS.DEFAULTS[k]~=nil then set[k] = v end end
  local A = {set=set}

  function A.pieces(digest)
    local out = {}
    for _,h in ipairs(list(digest.heroes)) do
      out[#out+1] = {id=h.seat, name=h.seat, hero=h.hero, acts=1, actions=heroInfo(h).actions or 4,
        space=h.space or 'Hospital', items=list(h.items), cure=h.cure, person=h.person}
    end
    return out
  end

  function A.objectives(digest)
    local out = {}
    for _,m in ipairs(monsterList(digest)) do
      local p = progress(digest, m, 'task')
      out[#out+1] = {id=m..'-task', name=MONSTER_NAMES[m]..'\'s task', monster=m, kind='task', value=0,
        progress=p>=1 and 1 or math.min(p, 0.95), enables={{objective=m..'-defeat', factor=1}}}
      -- Each defeat lifts the win, which nobody works: it is done as soon as the last defeat is.
      out[#out+1] = {id=m..'-defeat', name=MONSTER_NAMES[m], monster=m, kind='defeat', value=set.defeatValue,
        progress=0, needs={m..'-task'}, enables={{objective='win', add=1000}}}
    end
    -- The win: every Monster defeated. It is every template's goal, so the plan's tempo is the game's, not one Monster's.
    local needs = {}
    for _,o in ipairs(out) do if o.kind=='defeat' then needs[#needs+1] = o.id end end
    if #needs>0 then out[#out+1] = {id='win', name='the win', kind='win', value=set.winValue, progress=0, needs=needs} end
    do
      -- Worth the Terror the Villagers would be expected to add before they are home: each Monster Phase's expected
      -- Villager losses now, over the rounds a walk home takes.
      local th = HS.threat(digest)
      local villagerOnly = 0
      local people = {}
      for _,v in ipairs(list(digest.villagers)) do people[#people+1] = {villager=v.name, space=v.space} end
      for name, entries in pairs(th.strikes) do
        local mon = inGame(digest, name)
        for _,e in ipairs(entries) do villagerOnly = villagerOnly+e.p*strikeTerror(name, mon.space, people, e.move, e.dice) end
      end
      -- Always listed, done while nobody is out, so a plan isn't broken each time a Villager comes or goes.
      local done = 0
      if #list(digest.villagers)==0 or villagerOnly==0 then done = 1 end
      out[#out+1] = {id='villagers', name='the Villagers', kind='villagers', value=set.villagerValue*villagerOnly*3, progress=done}
    end
    return out
  end

  -- The clock: a round is one turn for every Hero, a Monster card each. Rounds left are the cards left over the Heroes,
  -- or fewer when the Terror expected each round would reach the skull first.
  -- The Terror a card adds is the next Monster Phase's expected Terror or, when that is lower, what this game's cards
  -- have added so far, blended with terrorPerCard (games lost to Terror reach the skull about round 22).
  function A.clock(digest)
    local heroes = math.max(1, #list(digest.heroes))
    local left = math.max(1, math.floor((digest.cardsLeft or 30)/heroes)+1)
    local th = HS.threat(digest)
    local drawn = #list(digest.discard)
    local seen = ((digest.terror or 0)+set.terrorPerCard*set.terrorPrior)/(drawn+set.terrorPrior)
    local perRound = math.max(th.total, seen)*heroes
    local room = (digest.terrorMax or 7)-(digest.terror or 0)
    if perRound>0 then left = math.min(left, math.max(1, room/perRound)) end
    return {now=digest.round or 1, left=left}
  end

  function A.rate(piece, objective, sit, from)
    local digest = sit.view
    sit.strikes = sit.strikes or HS.strikes(digest)
    if objective.kind=='win' then return 0, 0, 0 end
    local place, work = demand(digest, objective, piece, set)
    local remaining = 1-math.min(1, objective.progress or 0)
    if not place or work<=0 then return 0, 0, 0 end
    local start = piece.space
    if from~=nil then
      local before = sit.objective[from]
      start = before and demand(digest, before, piece, set) or piece.space
    end
    local walk = dist(start, place)
    local special = (data().heroes[piece.hero] or {}).special
    if special=='go-anywhere' then walk = math.min(walk, 1) end
    if special=='go-to-monster' and objective.kind=='defeat' then walk = math.min(walk, 1) end
    local travel = math.min(walk, 12)/piece.actions
    if objective.monster=='creature' and objective.kind=='defeat' and isWater(place) then travel = travel+set.waterTravel end
    -- Progress a turn: the Hero's actions over the work the rest of the objective takes.
    local rate = piece.actions/math.max(1, work)*remaining
    local risk = set.terrorValue*exposure(digest, sit.strikes, place, #list(piece.items))*math.max(1, #sit.pieces)
    return rate, travel, risk
  end

  -- One plan shape per Monster left: the win, with that Monster first (Heroes whose step is done move on to the
  -- first one still open), the Villagers along the way.
  function A.templates(sit)
    local out = {}
    if not sit.objective.win then return out end
    for _,o in ipairs(sit.objectives) do
      if o.kind=='defeat' then
        local steps = {}
        steps[1] = 'villagers'
        steps[#steps+1] = o.monster..'-defeat'
        out[#out+1] = {id='first-'..o.monster, name=MONSTER_NAMES[o.monster]..' first', goal='win', steps=steps}
      end
    end
    return out
  end

  -- For a floor in Lua: the intent's weight for an option aimed at the planned Monster.
  function A.steer(intent, option, score)
    if intent.monster and option.monster==intent.monster then return intent.weight*10 end
    return 0
  end

  function A.explain(plan, sit)
    local unknown = {}
    for _,h in ipairs(list(sit.view.heroes)) do
      for _,it in ipairs(list(h.items)) do if it.strength==nil then unknown[#unknown+1] = 'Item strengths not yet learned' break end end
      if #unknown>0 then break end
    end
    return {unknown=unknown}
  end

  return A
end

-- The planner --------------------------------------------------------------------------------------------------------
function HS.planner(settings, core)
  local c = {}
  for k,v in pairs(HS.CORE) do c[k] = v end
  for k,v in pairs(core or {}) do c[k] = v end
  return {adapter=HS.adapter(settings), core=StrategyCore.settings(c) or StrategyCore.settings(HS.CORE),
    current=nil, stated={}, observed={}, watch={}, signature=nil, lastTurn=nil}
end

local function monsterOf(target)
  if type(target)~='string' then return nil end
  return target:match('^(%a+)%-')
end

-- Where each Monster's work is for a Hero standing at space (for watching which way a person walks).
local function workPlaces(digest)
  local out = {}
  for _,m in ipairs(monsterList(digest)) do
    local mon = inGame(digest, m)
    local places = {mon.space}
    local fixed = ({mummy='Museum', creature='Camp', wolfman='Laboratory', invisibleman='Precinct'})[m]
    if fixed and progress(digest, m, 'task')<1 then places = {fixed} end
    if m=='dracula' and #list(digest.coffins)>0 then places = list(digest.coffins) end
    out[m] = places
  end
  return out
end
local function nearestWork(places, space)
  local best = INF
  for _,p in ipairs(places) do local d = dist(space, p) if d<best then best = d end end
  return best
end

-- A person's Hero that has walked towards the same Monster's work on two turns in a row is taken to be working on it.
local function watchPeople(planner, digest)
  local places = workPlaces(digest)
  for _,h in ipairs(list(digest.heroes)) do
    if h.person then
      local w = planner.watch[h.seat] or {}
      planner.watch[h.seat] = w
      if digest.turn==h.seat and w.turn~=digest.round then
        w.turn, w.start = digest.round, h.space
      elseif digest.turn~=h.seat and w.start and w.done~=w.turn then
        w.done = w.turn
        local best, gain = nil, 0
        for _,m in ipairs(monsterList(digest)) do
          local g = nearestWork(places[m], w.start)-nearestWork(places[m], h.space)
          if g<INF and g>gain then best, gain = m, g end
        end
        if best and best==w.toward then w.streak = (w.streak or 1)+1 elseif best then w.toward, w.streak = best, 1 else w.toward, w.streak = nil, 0 end
        if best and w.streak>=2 then planner.observed[h.seat] = best else planner.observed[h.seat] = nil end
      end
    end
  end
end

-- The objective a Monster's intent stands for now: its task until done, then its defeat.
local function workOn(digest, m)
  if not inGame(digest, m == 'bride' and 'frankenstein' or m) then return nil end
  if progress(digest, m, 'task')>=1 then return m..'-defeat' end
  return m..'-task'
end

local function signature(digest)
  local parts = {}
  for _,m in ipairs(monsterList(digest)) do parts[#parts+1] = m..string.format('%.3f', progress(digest, m, 'task')) end
  parts[#parts+1] = tostring(#list(digest.villagers))
  for _,h in ipairs(list(digest.heroes)) do parts[#parts+1] = h.seat..(h.space and 'u' or 'd') end
  return table.concat(parts, ',')
end

local function intentsOf(plan, digest, set)
  local out = {}
  if not plan then return out end
  for _,t in ipairs(plan.tasks or {}) do
    local m = monsterOf(t.target)
    local colours = {}
    local seen = {}
    local function add(id) for _,c in ipairs(COLOURS[id] or {}) do if not seen[c] then seen[c] = true; colours[#colours+1] = c end end end
    if t.target then add(t.target) end
    if m then add(m..'-task'); add(m..'-defeat') end
    out[t.piece] = {task=t.task, target=t.target, monster=m, colours=colours, because=t.because}
  end
  return out
end

function HS.update(planner, digest, stated)
  local started = os.clock()
  for seat, s in pairs(stated or {}) do
    if type(s)=='table' and s.monster then planner.stated[seat] = s.monster else planner.stated[seat] = nil end
  end
  watchPeople(planner, digest)
  -- Fixed tasks: what people said, else what they were seen doing, as the objective that Monster needs now.
  local triggers = {}
  local fixed = {}
  for _,h in ipairs(list(digest.heroes)) do
    local m = planner.stated[h.seat] or planner.observed[h.seat]
    local target = m and workOn(digest, m) or nil
    if target then fixed[h.seat] = target end
    local had = planner.current and planner.current.fixed and planner.current.fixed[h.seat]
    if target and not (had and had.target==target) then
      triggers[#triggers+1] = {kind='intent', piece=h.seat, task='work', target=target}
    elseif not target and had then
      triggers[#triggers+1] = {kind='intent', piece=h.seat, task=nil}
    end
  end
  local sig = signature(digest)
  if planner.signature and sig~=planner.signature then triggers[#triggers+1] = {kind='progress'} end
  planner.signature = sig
  local r = StrategyCore.decide(planner.adapter, digest, planner.current, triggers, planner.core)
  planner.current = r.plan
  local th = HS.threat(digest)
  local plan = r.plan
  return {
    plan=plan, intents=intentsOf(plan, digest), why=r.why, reason=r.reason, changed=r.changed,
    threat={strikes=th.strikes, perMonster=th.perMonster, total=th.total},
    line=HS.line(plan, digest.turn, digest), ms=(os.clock()-started)*1000,
  }
end

-- Words: the plan as one line from the speaking seat. "I take Dracula; Blue, you take the Creature." -----------------
local function taskWords(t)
  if not t or t.task=='reserve' or not t.target then return nil end
  if t.target=='villagers' then return 'the Villagers' end
  local m = monsterOf(t.target)
  local name = MONSTER_NAMES[m] or m
  return name
end
function HS.line(plan, seat, digest)
  if not plan then return nil end
  local byPiece, parts = {}, {}
  for _,t in ipairs(plan.tasks or {}) do byPiece[t.piece] = t end
  local person = {}
  for _,h in ipairs(list(digest and digest.heroes)) do person[h.seat] = h.person end
  local mine = taskWords(byPiece[seat])
  if mine then
    local verb = 'I take '
    if mine=='the Villagers' then verb = 'I see to ' end
    parts[#parts+1] = verb..mine
  end
  for _,t in ipairs(plan.tasks or {}) do
    if t.piece~=seat then
      local w = taskWords(t)
      if w then
        local verb = ' takes '
        if person[t.piece] then verb = ', you take ' end
        if w=='the Villagers' then if person[t.piece] then verb = ', you see to ' else verb = ' sees to ' end end
        parts[#parts+1] = t.piece..verb..w
      end
    end
  end
  if #parts==0 then return nil end
  return table.concat(parts, '; ')..'.'
end

-- A JSON entry point for the Node side: one planner per match, kept in this Lua state.
HS.matches = HS.matches or {}
function HS.request(text)
  local J = Workshop.json
  local req = J.decode(text)
  local key = tostring(req.match or 'default')
  local planner = HS.matches[key]
  if not planner or req.reset then
    planner = HS.planner(req.settings, req.core)
    HS.matches = {[key]=planner} -- one match at a time per Lua state
  end
  local r = HS.update(planner, req.digest, req.stated)
  local tasks = J.array({})
  if r.plan then
    for k,t in ipairs(r.plan.tasks) do tasks[k] = {piece=t.piece, task=t.task, target=t.target or J.null, because=t.because} end
  end
  local strikes = {}
  for name, entries in pairs(r.threat.strikes) do
    local e = J.array({})
    for k,x in ipairs(entries) do e[k] = {p=x.p, move=x.move, dice=x.dice} end
    strikes[name] = e
  end
  local intents = {}
  for seat, i in pairs(r.intents) do
    local colours = J.array({})
    for k,c in ipairs(i.colours) do colours[k] = c end
    intents[seat] = {task=i.task, target=i.target or J.null, monster=i.monster or J.null, colours=colours, because=i.because}
  end
  return J.encode({
    ok=true, why=r.why, reason=r.reason or J.null, changed=r.changed, ms=r.ms, line=r.line or J.null,
    plan=r.plan and {id=r.plan.id, goal=r.plan.goal, score=r.plan.score, madeAt=r.plan.madeAt,
      finish=(r.plan.expect.finish<INF) and r.plan.expect.finish or J.null, chance=r.plan.expect.chance, tasks=tasks} or J.null,
    intents=intents, threat={strikes=strikes, perMonster=r.threat.perMonster, total=r.threat.total},
  })
end

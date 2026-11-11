-- Horrified with no Tabletop Simulator, for the benchmark and the Horrified player's tests (test/bench, never part of
-- the table agent). It uses the real rules logic (tts/horrified/rules.lua) and the real table agent's legal actions
-- (tts/horrified/actions.lua), and gives views in the same shape as the agent (tts/horrified/agent.lua, protocol
-- version 2 in docs/multi-seat.md): the public view, and each seat's view with its legal actions and labels.
--
-- As the agent does: an action that moves or takes from another seat's Hero answers 'waiting' and asks that seat
-- (one seat after another); a seat that could play a Perk out of turn is offered 'pass', which holds until the next
-- round. Unlike the agent, the Monster Phase runs at once with seeded dice, and its two questions (block when hit,
-- whom to attack) follow a fixed policy: block from Terror blockFromTerror, attack the first Hero offered.
HorrifiedBench = {}
local B = HorrifiedBench
local H, D, J, HA = Horrified, HorrifiedData, Workshop.json, HorrifiedActions

local function list(t) local out = J.array({}) for i,v in ipairs(t or {}) do out[i] = v end return out end
local function sortedKeys(t) local out = {} for k in pairs(t) do out[#out+1] = k end table.sort(out, function(a,b) return tostring(a)<tostring(b) end) return out end
local function indexOf(t, v) for i,x in ipairs(t) do if x==v then return i end end return nil end

-- A made-up bag of 60 Items: the colours and strengths of most of the real tokens aren't known yet (data.lua says
-- 29 of 39 kinds are unseen), so the benchmark uses an even spread. Its results are only a guide until then.
local STRENGTHS = {1, 2, 2, 3, 3, 4, 4, 5, 2, 6}
local function madeUpItems()
  local places = {}
  for _,name in ipairs(sortedKeys(D.board.spaces)) do if D.board.spaces[name].kind=='place' then places[#places+1] = name end end
  local out = {}
  for i=1,60 do
    out[i] = {name='Item '..i, colour=({'red','blue','yellow'})[(i-1)%3+1], strength=STRENGTHS[(i-1)%#STRENGTHS+1], place=places[(i*7)%#places+1]}
  end
  return out
end

local function bump() B.revision = B.revision+1; B.cache = {} end
local function announce(text)
  B.seq = B.seq+1
  B.announcements[#B.announcements+1] = {seq=B.seq, text=text}
  while #B.announcements>10 do table.remove(B.announcements, 1) end
end
-- What happened, for the benchmark's record: a count of each kind of event, the strengths of the Items drawn, and
-- hits taken and blocked.
local function tally()
  for _,entry in ipairs(B.s.lastLog or {}) do
    B.stats[entry.kind] = (B.stats[entry.kind] or 0)+1
    if entry.kind=='item' then
      local n = B.s.items[entry.item].strength
      local key = n and tostring(n) or 'unknown'
      B.drawn[key] = (B.drawn[key] or 0)+1
    elseif entry.kind=='attack' then
      B.stats.hits = (B.stats.hits or 0)+(entry.hits or 0)
      B.stats.powers = (B.stats.powers or 0)+(entry.powers or 0)
    elseif entry.kind=='blocked' then
      B.stats.hitsBlocked = (B.stats.hitsBlocked or 0)+(entry.hits or 0)
    end
  end
  B.s.lastLog = {}
end

-- config: {seed, seats = [{colour, hero, controller}] in turn order, monsters, blockFromTerror, started, and for tests
-- a position: at, boardItems, heroItems, items, startItems, monsterDeck, perkDeck, shuffle}
function B.new(configJson)
  local c = J.decode(configJson)
  local heroes = {}
  for i,seat in ipairs(c.seats) do heroes[i] = seat.hero end
  local heroItems = nil
  if c.heroItems then heroItems = {} for i,specs in ipairs(c.heroItems) do heroItems[i] = specs end end
  B.c = c
  B.s = H.new{heroes=heroes, monsters=c.monsters, seed=c.seed, items=c.items or madeUpItems(), at=c.at, boardItems=c.boardItems,
    heroItems=heroItems, startItems=c.startItems, monsterDeck=c.monsterDeck, perkDeck=c.perkDeck, shuffle=c.shuffle}
  B.order, B.controllers = {}, {}
  for i,seat in ipairs(c.seats) do B.order[i] = seat.colour; B.controllers[seat.colour] = seat.controller or 'buddy' end
  B.started = c.started ~= false
  B.status, B.revision, B.round, B.seq = 'running', 1, 1, 0
  B.announcements, B.passes, B.pending, B.stats, B.drawn, B.phases = {}, {}, nil, {}, {}, {}
  B.matchId = 'horrified-bench-'..math.floor(c.seed or 0)
  B.cache = {}
  tally()
  return 'ok'
end

local function seatIndex(colour) return indexOf(B.order, colour) end
local function current() return B.order[B.s.turn] end
local function over() return B.s.phase=='won' or B.s.phase=='lost' end
local function playing() return B.started and not over() and B.s.phase=='hero' end

-- Legal actions ------------------------------------------------------------------------------------------------
local function legalFor(colour)
  local key = B.revision..':'..colour
  if B.cache[key] then return B.cache[key] end
  local out = {}
  if B.started and B.status=='running' and not over() then
    if B.pending then
      if B.pending.seat==colour then out = {{type='consent', answer='yes', label='Yes'}, {type='consent', answer='no', label='No'}} end
    elseif playing() then
      local i = seatIndex(colour)
      if i then
        out = HA.legal(B.s, i)
        if i~=B.s.turn and #B.s.heroes[i].perks>0 and B.passes[colour]~=B.round then out[#out+1] = {type='pass', label='No Perk for now'} end
      end
    end
  end
  for n,a in ipairs(out) do
    a.id = B.revision..':'..n
    if a.consentHero then a.needsConsentFrom = B.order[a.consentHero] end
  end
  B.cache[key] = out
  return out
end

-- Views, in the agent's shape ------------------------------------------------------------------------------------
local function itemView(id)
  local it = B.s.items[id]
  return {id=id, name=it.name, colour=it.colour, strength=it.strength or J.null, place=it.place}
end
local function stateView()
  local s = B.s
  local heroes = J.array({})
  for i,h in ipairs(s.heroes) do
    local items, perks = J.array({}), J.array({})
    for k,id in ipairs(h.items) do items[k] = itemView(id) end
    for k,card in ipairs(h.perks) do local key = H.perkOf(card); perks[k] = {card=card, perk=key, text=D.perks[key].text} end
    heroes[i] = {seat=B.order[i], hero=h.id, space=h.space or J.null, items=items, perks=perks, cure=h.cure==true, soul=s.soul==i, hunted=s.hunted==i, actions=D.heroes[h.id].actions}
  end
  local monsters = {}
  for name,m in pairs(s.monsters) do monsters[name] = {space=m.space or J.null, defeated=m.defeated==true} end
  local villagers = {}
  for name,space in pairs(s.villagers) do villagers[name] = space end
  local board = {}
  for space,l in pairs(s.at) do if #l>0 then local out = J.array({}) for k,id in ipairs(l) do out[k] = itemView(id) end board[space] = out end end
  local discard = J.array({}) for k,id in ipairs(s.discard) do discard[k] = itemView(id) end
  local coffins = J.array({}) for _,place in ipairs(D.monsters.dracula.coffins) do if s.coffins[place] then coffins[#coffins+1] = place end end
  local tablet = {} for spot,sc in pairs(s.tablet) do tablet[spot] = {n=sc.n, up=sc.up} end
  local cure = J.array({}) for j,id in pairs(s.cureSpots) do cure[j] = id and itemView(id) or J.null end
  local evidence = {} for place,id in pairs(s.evidence) do evidence[place] = itemView(id) end
  return {terror=s.terror, terrorMax=D.terrorTrack.skull, frenzy=s.frenzy or J.null, monsters=monsters, heroes=heroes, villagers=villagers,
    items=board, bagCount=#s.bag, discard=discard, monsterDeckCount=#s.monsterDeck, perkDeckCount=#s.perkDeck,
    monsterDiscard=list(s.monsterDiscard), perkDiscard=list(s.perkDiscard), lastCard=J.null, coffins=coffins, smashed=s.smashed,
    tablet=tablet, boat=s.boat, boatLength=#D.boatPath, cureSpots=cure, evidence=evidence, humanity=s.humanity or {},
    skipMonster=s.skipMonster==true, unknownItems=J.array({}), learnedItems={}}
end
local function waitingFor()
  local out = J.array({})
  if not playing() or B.status~='running' then return out end
  if B.pending then out[1] = {seat=B.pending.seat, kind='consent'}; return out end
  out[1] = {seat=current(), kind='turn'}
  for i,h in ipairs(B.s.heroes) do
    local colour = B.order[i]
    if colour~=current() and #h.perks>0 and B.passes[colour]~=B.round then out[#out+1] = {seat=colour, kind='perk'} end
  end
  return out
end
local function publicView()
  local seats = J.array({})
  for i,colour in ipairs(B.order) do seats[i] = {colour=colour, controller=B.controllers[colour], hero=B.s.heroes[i].id, team='heroes'} end
  local result, winner, note = J.null, J.null, ''
  if over() then
    winner = B.s.phase=='won' and 'heroes' or 'monsters'; result = B.s.phase
    note = B.s.phase=='won' and 'Every Monster is defeated: the village is saved!' or ('The Monsters win. '..(({terror='Terror reached the skull.', time='The Monster deck ran out.'})[B.s.reason] or ''))
  end
  return {ok=true, protocol=2, game='horrified', set='universal', matchId=B.matchId, revision=B.revision,
    phase=(not B.started and 'seating') or (over() and 'finished') or 'playing', status=B.status, busy=false, round=B.round, note=note,
    seats=seats, turn=playing() and {seat=current(), step='hero', actionsLeft=B.s.actions} or J.null, waitingFor=waitingFor(),
    monsters=list(B.c.monsters), state=stateView(), announcements=list(B.announcements), winner=winner, result=result}
end

function B.public() return J.encode(publicView()) end

function B.view(colour)
  local v = publicView()
  v.seat = colour
  v.you = {}
  local acts = J.array({})
  for n,a in ipairs(legalFor(colour)) do
    local shown = {}
    for k,x in pairs(a) do if k~='rules' and k~='consentHero' then shown[k] = x end end
    if a.items then local l = J.array({}) for k,id in ipairs(a.items) do l[k] = itemView(id) end shown.items = l end
    acts[n] = shown
  end
  v.legalActions = acts
  v.decision = J.null
  if B.pending and B.pending.seat==colour then v.decision = {kind='consent', prompt=B.pending.prompt, options=acts} end
  return J.encode(v)
end

-- Playing -------------------------------------------------------------------------------------------------------
local function monsterChoice(kind, options, detail)
  if kind=='block' then return (B.s.terror>=(B.c.blockFromTerror or 0)) and 'block' or 'yield' end
  return options[1]
end
local function copyLog(log)
  local out = J.array({})
  for i,e in ipairs(log or {}) do
    local c = {}
    for k,v in pairs(e) do
      if type(v)=='table' then
        if v.hero then c[k] = 'hero '..v.hero elseif v.villager then c[k] = v.villager else local l = J.array({}) for j,x in ipairs(v) do l[j] = x end c[k] = l end
      else c[k] = v end
    end
    out[i] = c
  end
  return out
end
local function runMonsterPhase()
  local s = B.s
  tally()
  local before = {terror=s.terror, frenzy=s.frenzy, round=B.round, turn=B.order[s.turn], cards=#s.monsterDeck}
  local ok, why = H.monsterPhase(s, {choose=monsterChoice})
  if not ok then error(why) end
  B.phases[#B.phases+1] = {round=before.round, turn=before.turn, terrorBefore=before.terror, terrorAfter=s.terror,
    frenzyBefore=before.frenzy or J.null, frenzyAfter=s.frenzy or J.null, cardsBefore=before.cards, cardsAfter=#s.monsterDeck, log=copyLog(s.lastLog)}
  tally()
  B.round = B.round+1
  if s.phase=='won' then announce('The Heroes won.') elseif s.phase=='lost' then announce('The Monsters won.') end
end
local function apply(colour, action)
  local s = B.s
  s.lastLog = {}
  local ok, why = HA.apply(s, seatIndex(colour), action)
  if not ok then return false, why end
  tally()
  announce(colour..': '..action.label..'.')
  bump()
  if action.type=='end' and s.phase=='monster' then runMonsterPhase() end
  return true
end

-- Applies one of a seat's legal actions: 'applied', 'waiting' (another seat must agree), 'rejected', or 'stale' for
-- an action ID from an older revision. A person's seat plays on the table, so act turns it down unless asPerson.
function B.act(colour, actionId, asPerson)
  local i = seatIndex(colour)
  if not i then return 'rejected' end
  if B.controllers[colour]~='buddy' and not asPerson then return 'rejected' end
  if tonumber(string.match(actionId or '', '^(%d+):'))~=B.revision then return 'stale' end
  local action
  for _,a in ipairs(legalFor(colour)) do if a.id==actionId then action = a end end
  if not action then return 'rejected' end
  if action.type=='pass' then B.passes[colour] = B.round; bump(); return 'applied' end
  if action.type=='consent' then
    local p = B.pending
    if action.answer=='yes' then
      if #p.rest>0 then p.seat = table.remove(p.rest, 1); bump(); return 'applied' end
      B.pending = nil
      announce(colour..' agrees.')
      if not apply(p.actor, p.action) then bump() end
      return 'applied'
    end
    B.pending = nil
    announce(colour..' says no, so '..p.actor..' chooses again.')
    bump()
    return 'applied'
  end
  local others = {}
  if action.rules.perk then others = H.checkPerk(B.s, i, action.rules.perk, action.rules.args) or {}
  elseif action.consentHero then others = {action.consentHero} end
  if #others>0 then
    local rest = {} for k=2,#others do rest[#rest+1] = B.order[others[k]] end
    B.pending = {seat=B.order[others[1]], actor=colour, action=action, rest=rest, prompt=B.order[others[1]]..', '..colour..' asks: '..action.label..'. Do you agree?'}
    bump()
    return 'waiting'
  end
  return apply(colour, action) and 'applied' or 'rejected'
end

-- A person plays the nth of their legal actions on the table.
function B.personAct(colour, n)
  local a = legalFor(colour)[n]
  if not a then return 'none' end
  return B.act(colour, a.id, true)
end

function B.control(command, colour)
  if command=='start' then if B.started then return 'rejected' end B.started = true
  elseif command=='pause' then B.status = 'paused'
  elseif command=='resume' then B.status = 'running'
  elseif command=='done' then
    if not playing() or current()~=colour or B.controllers[colour]~='person' then return 'rejected' end
    apply(colour, {type='end', label='Ends the Hero Phase', rules={type='end'}})
    return 'applied'
  elseif command=='yes' or command=='no' then
    if not B.pending or B.pending.seat~=colour or B.controllers[colour]~='person' then return 'rejected' end
    return B.act(colour, legalFor(colour)[command=='yes' and 1 or 2].id, true)
  elseif command=='takeover' then B.controllers[colour] = 'person'
  elseif command=='release' then B.controllers[colour] = 'buddy'
  else return 'rejected' end
  bump()
  return 'applied'
end

-- Something changed on the table without a move (for the stale-decision test).
function B.touch() bump(); return 'applied' end

-- How far each Monster's task got.
local function progress()
  local s = B.s
  local out = {}
  for name,m in pairs(s.monsters) do
    local p = {defeated=m.defeated==true}
    if name=='dracula' then p.smashed = s.smashed
    elseif name=='mummy' then
      local placed = 0
      for k=1,6 do local sc = s.tablet[tostring(k)]; if sc and sc.n==k and sc.up then placed = placed+1 end end
      p.scarabsInPlace = placed
    elseif name=='frankenstein' or name=='bride' then p.humanity = (s.humanity or {})[name] or 0; p.target = D.monsters[name].target
    elseif name=='creature' then p.boat = s.boat; p.lair = #D.boatPath
    elseif name=='wolfman' then
      local filled = 0 for _,id in pairs(s.cureSpots) do if id then filled = filled+1 end end
      p.cureSpotsFilled = filled
      local cured = false for _,h in ipairs(s.heroes) do if h.cure then cured = true end end
      p.cure = cured
    elseif name=='invisibleman' then local n = 0 for _ in pairs(s.evidence) do n = n+1 end p.evidence = n end
    out[name] = p
  end
  return out
end

function B.state()
  local s = B.s
  tally()
  local alive = 0
  for name in pairs(s.monsters) do if not s.monsters[name].defeated then alive = alive+1 end end
  local villagersOut = 0 for _ in pairs(s.villagers) do villagersOut = villagersOut+1 end
  return J.encode({phase=s.phase, reason=s.reason or J.null, terror=s.terror, turns=B.round, monstersLeft=alive, cardsLeft=#s.monsterDeck,
    events=B.stats, drawn=B.drawn, progress=progress(), villagersOut=villagersOut})
end

-- Every Monster Phase so far, for checking against the rule sheet.
function B.trace() return J.encode(J.array(B.phases)) end

-- A look-ahead player, for comparison with the Node heuristic (benchmark only). It tries each of the current Hero's
-- legal actions on a copy of the rules state and scores the result, and for the best few also the best action
-- after it. The score counts what wins the game (Monsters defeated, task progress, Villagers home) against what
-- loses it (Terror), and how exposed each Hero and Villager is to the Monsters when the turn ends: a Hero with no
-- Items to block with is the most at risk. Perks are passed; another player's request is agreed to.
local function copyState(s)
  local function deep(v) if type(v)~='table' then return v end local out = {} for k,x in pairs(v) do out[k] = deep(x) end return out end
  local c = {}
  for k,v in pairs(s) do c[k] = (k=='board' or k=='cards') and v or deep(v) end
  return c
end
local function colourSum(s, ids, colour)
  local n = 0
  for _,id in ipairs(ids) do local it = s.items[id]; if it.colour==colour then n = n+(it.strength or 0) end end
  return n
end
local function has(s, ids, colour) for _,id in ipairs(ids) do if s.items[id].colour==colour then return true end end return false end

-- The places where a Hero holding these Items could do something useful now.
local function goalsOf(s, hero)
  local out = {}
  local function add(space, value) if space then out[#out+1] = {space=space, value=value} end end
  local items = hero.items
  local function live(name) return s.monsters[name] and not s.monsters[name].defeated end
  if live('dracula') then
    if next(s.coffins)~=nil and colourSum(s, items, 'red')>=6 then for place in pairs(s.coffins) do add(place, 40) end end
    if next(s.coffins)==nil and colourSum(s, items, 'yellow')>=6 then add(s.monsters.dracula.space, 80) end
  end
  if live('mummy') then
    local placed = 0 for k=1,6 do local sc = s.tablet[tostring(k)]; if sc and sc.n==k and sc.up then placed = placed+1 end end
    if placed<6 and has(s, items, 'yellow') then add('Museum', 30) end
    if placed==6 and colourSum(s, items, 'red')>=9 then add(s.monsters.mummy.space, 80) end
  end
  for _,pair in ipairs({{'frankenstein','yellow'}, {'bride','blue'}}) do
    if live(pair[1]) and has(s, items, pair[2]) then add(s.monsters[pair[1]].space, 30) end
  end
  if live('creature') then
    local lair = #HorrifiedData.boatPath
    if s.boat<lair and #items>0 then add('Camp', 30) end
    if s.boat>=lair and has(s, items, 'red') and has(s, items, 'blue') and has(s, items, 'yellow') then add(s.monsters.creature.space, 80) end
  end
  if live('wolfman') then
    local open = {} for j,id in pairs(s.cureSpots) do if not id then open[HorrifiedData.cureSpots[j]] = true end end
    for _,id in ipairs(items) do local it = s.items[id]; if it.colour=='blue' and it.strength and open[it.strength] then add('Laboratory', 30); break end end
    if hero.cure and colourSum(s, items, 'red')>=6 then add(s.monsters.wolfman.space, 80) end
  end
  if live('invisibleman') then
    local missing = {} for _,place in ipairs(HorrifiedData.evidence) do if not s.evidence[place] then missing[place] = true end end
    local any = next(missing)~=nil
    for _,id in ipairs(items) do if missing[s.items[id].place] then add('Precinct', 30); break end end
    if not any and colourSum(s, items, 'red')>=9 then add(s.monsters.invisibleman.space, 80) end
  end
  for space,l in pairs(s.at) do if #l>0 then add(space, 4*#l) end end
  return out
end

function B.value(s, w)
  if s.phase=='won' then return 1e7 end
  if s.phase=='lost' then return -1e7 end
  local D = HorrifiedData
  local v = -w.terror*s.terror
  for name,m in pairs(s.monsters) do if m.defeated then v = v+w.defeat end end
  v = v+w.coffin*(s.smashed or 0)
  if s.monsters.mummy and not s.monsters.mummy.defeated then
    local placed = 0 for k=1,6 do local sc = s.tablet[tostring(k)]; if sc and sc.n==k and sc.up then placed = placed+1 end end
    v = v+w.scarab*placed
  end
  for _,who in ipairs({'frankenstein','bride'}) do
    if s.monsters[who] and not s.monsters[who].defeated then v = v+w.humanity*math.min((s.humanity or {})[who] or 0, D.monsters[who].target)/D.monsters[who].target end
  end
  if s.monsters.creature and not s.monsters.creature.defeated then v = v+w.boat*(s.boat-1)/(#D.boatPath-1) end
  if s.monsters.wolfman and not s.monsters.wolfman.defeated then
    for _,id in pairs(s.cureSpots) do if id then v = v+w.cureSpot end end
    for _,h in ipairs(s.heroes) do if h.cure then v = v+w.cureSpot*2 end end
  end
  if s.monsters.invisibleman and not s.monsters.invisibleman.defeated then for _ in pairs(s.evidence) do v = v+w.evidence end end
  -- Where the Monsters can reach: their distances to every space (the Creature by water too).
  local reach = {}
  for name,m in pairs(s.monsters) do if not m.defeated and m.space then reach[#reach+1] = H.distances(s, m.space, name=='creature') end end
  local function threat(space)
    local t = 0
    for _,dist in ipairs(reach) do local d = dist[space]; if d and d<=3 then t = t+1/(1+d) end end
    return t
  end
  for _,h in ipairs(s.heroes) do
    if not h.space then v = v-w.heroDown else
      local n = #h.items
      v = v+w.item*math.min(n, 6)
      local exposed = (n==0 and w.bare) or (n==1 and w.thin) or w.covered
      v = v-threat(h.space)*exposed
      local best = 0
      local dist = H.distances(s, h.space, false)
      for _,g in ipairs(goalsOf(s, h)) do local d = dist[g.space]; if d then best = math.max(best, g.value*(w.decay^d)) end end
      v = v+best
    end
  end
  for name,space in pairs(s.villagers) do
    local d = H.distances(s, space, false)[D.villagers[name]] or 6
    v = v-w.villagerAway*d-threat(space)*w.villagerAtRisk
    -- A Hero standing with or next to a Villager can walk them home.
    for _,h in ipairs(s.heroes) do if h.space then local dh = H.distances(s, h.space, false)[space]; if dh and dh<=1 then v = v+w.escort end end end
  end
  v = v+w.perk*#(s.perkDeck and {} or {})
  return v
end

B.lookaheadWeights = {terror=60, defeat=400, coffin=45, scarab=18, humanity=90, boat=140, cureSpot=20, evidence=25, heroDown=40,
  item=5, bare=60, thin=25, covered=8, decay=0.75, villagerAway=4, villagerAtRisk=30, escort=6, perk=0}

-- The look-ahead player's choice for a seat: an action ID, or pass, or yes to a request.
function B.lookahead(colour, weightsJson)
  local w = B.lookaheadWeights
  if weightsJson then for k,x in pairs(J.decode(weightsJson)) do w[k] = x end end
  local acts = legalFor(colour)
  if #acts==0 then return '' end
  if B.pending and B.pending.seat==colour then return acts[1].id end
  local i = seatIndex(colour)
  if i~=B.s.turn then for _,a in ipairs(acts) do if a.type=='pass' then return a.id end end return acts[1].id end
  local function after(s, action)
    local c = copyState(s)
    c.lastLog = {}
    local ok = HA.apply(c, i, action)
    if not ok then return nil end
    return c
  end
  local scored = {}
  for _,a in ipairs(acts) do
    if a.type~='perk' and a.type~='pass' and not a.consentHero then
      local c = a.type=='end' and B.s or after(B.s, a)
      if c then scored[#scored+1] = {a=a, v=B.value(c, w), s=c} end
    end
  end
  table.sort(scored, function(x, y) return x.v>y.v end)
  -- Two steps for the best few: an action that sets up a better one next is worth that one.
  for k=1,math.min(5, #scored) do
    local first = scored[k]
    if first.a.type~='end' and first.s.phase=='hero' and first.s.actions>0 then
      for _,b in ipairs(HA.legal(first.s, i, {noPerks=true})) do
        if b.type~='end' and not b.consentHero then
          local c = after(first.s, b)
          if c then local v2 = B.value(c, w); if v2>first.v then first.v2 = math.max(first.v2 or -1e9, v2) end end
        end
      end
      if first.v2 then first.v = math.max(first.v, first.v2-1) end
    end
  end
  table.sort(scored, function(x, y) return x.v>y.v end)
  return scored[1] and scored[1].a.id or acts[1].id
end

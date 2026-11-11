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
local function tally()
  for _,entry in ipairs(B.s.lastLog or {}) do B.stats[entry.kind] = (B.stats[entry.kind] or 0)+1 end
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
  B.announcements, B.passes, B.pending, B.stats = {}, {}, nil, {}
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
local function runMonsterPhase()
  local s = B.s
  tally()
  local ok, why = H.monsterPhase(s, {choose=monsterChoice})
  if not ok then error(why) end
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

function B.state()
  local s = B.s
  tally()
  local alive = 0
  for name in pairs(s.monsters) do if not s.monsters[name].defeated then alive = alive+1 end end
  return J.encode({phase=s.phase, reason=s.reason or J.null, terror=s.terror, turns=B.round, monstersLeft=alive, cardsLeft=#s.monsterDeck, events=B.stats})
end

-- The Flamme Rouge table agent: Buddy plays one team on the Workshop table and marshals the race (decisions 3 to 9
-- in docs/workshop-attach.md). Positions live in the rules engine; cards live on the table. Buddy's view is built
-- from the public race, Buddy's own drawn cards and its own piles. It never reads the human's hand or deck, and
-- only checks which deck a face-down card on a commit spot comes from until the reveal turns it over.
FlammeRougeAgent = {}
local A = FlammeRougeAgent
local FR, FRT, G, J = FlammeRouge, FlammeRougeTable, Workshop.geometry, Workshop.json
A.VERSION = 'flamme-rouge-agent/1'
A.KINDS = {'R', 'S'}
A.RIDER = {R='Rouleur', S='Sprinteur'}
A.SPOT_REACH = 1.0
A.START_REACH = 1.25
A.NUDGE = 0.75
A.ANNOUNCEMENTS = 20
A.PAUSE = {say=1.2, move=0.8, slip=0.8, exhaust=0.5, discard=0.5}

function A.newState()
  return {revision=1, phase='setup', status='running', round=0, seq=0, announcements={},
    receipts={byId={}, order={}}, queue={}, nextStepAt=0}
end

local function bump(st) st.revision = st.revision+1 end
local function riderName(id)
  local side, kind = string.match(id, '^(%a+)%-(%a)$')
  return (side=='human' and 'your ' or "Buddy's ")..A.RIDER[kind]
end
local function capital(text) return (string.gsub(text, '^%l', string.upper)) end
local function say(st, T, text, loud)
  st.seq = st.seq+1
  st.announcements[#st.announcements+1] = {seq=st.seq, text=text}
  while #st.announcements>A.ANNOUNCEMENTS do table.remove(st.announcements, 1) end
  T.say(text, loud)
end
-- Something needs a person. kind 'reveal' or 'placement' clears by itself once the table is put right.
local function attention(st, T, note, kind)
  st.status = 'attention'; st.note = note; st.attentionKind = kind; bump(st)
  say(st, T, note, true)
  return false, note
end
local function settleStatus(st) if st.status=='attention' then st.status = 'running'; st.note = nil; st.attentionKind = nil end end
local function facing(P, team) return P.teams[team].toward==-1 and 0 or 180 end
local function lift(p, y) return {x=p.x, y=y, z=p.z} end

-- Physical helpers --------------------------------------------------------------------------------------------------
local function near(T, spot, reach, keep)
  local out = {}
  for _,obj in ipairs(T.objects()) do
    if (T.isCard(obj) or T.isDeck(obj)) and (not keep or keep(obj)) and G.distance(T.position(obj), spot)<=reach then out[#out+1] = obj end
  end
  table.sort(out, function(a, b) return T.position(a).y>T.position(b).y end)
  return out
end

local function lanePoint(st, pos, lane) local sq = st.squares[pos]; return sq and sq.lanes[lane] end
local function figurine(st, P, id)
  local side, kind = string.match(id, '^(%a+)%-(%a)$')
  return P.teams[st.teams[side]][kind].figurine
end
local function placeFigurine(st, T, P, id, pos, lane)
  local point = lanePoint(st, pos, lane) or lanePoint(st, #st.squares, lane)
  local obj = T.get(figurine(st, P, id))
  if obj and point then T.move(obj, {x=point.x, y=point.y+0.35, z=point.z}) end
end

-- The human's card for one rider, judged only by what anyone at the table can see: exactly one face-down card at
-- rest on the commit spot, with that kind of rider's back (the exhaustion deck for that rider shows it). Nothing
-- is read from the card itself until the reveal, which then checks it came from the right deck.
local function wrongDeck(kind) local rider = 'your '..A.RIDER[kind]; return 'The card on '..rider.."'s spot isn't one of "..rider.."'s cards. Swap it for one from the right deck." end
local function humanCard(st, T, P, kind)
  local spot = FRT.spots(P, st.teams.human, kind).commit
  local found = near(T, spot, A.SPOT_REACH)
  local rider = 'your '..A.RIDER[kind]
  if #found==0 then return nil, capital(rider)..' has no card on its marked spot yet.' end
  if #found>1 or T.isDeck(found[1]) then return nil, 'There is more than one card on '..rider.."'s spot. Leave just one there." end
  local card = found[1]
  if not T.settled(card) then return nil, 'Let go of the card on '..rider.."'s spot first." end
  if not T.faceDown(card) then return nil, 'The card on '..rider.."'s spot should be face down." end
  local ex = T.get(P.exhaustion[kind].deck)
  local want, got = ex and T.back(ex), T.back(card)
  if want and got and want~=got then return nil, wrongDeck(kind) end
  return card
end

local function buddyCard(st, T, P, kind)
  local c = st.buddy.committed[kind]
  local obj = c and T.get(c.guid)
  local spot = FRT.spots(P, st.teams.buddy, kind).commit
  if not obj or G.distance(T.position(obj), spot)>A.SPOT_REACH then
    return nil, "Buddy's "..A.RIDER[kind].." card has been moved off its spot. Put it back face down on Buddy's marked spot, then press Reveal again."
  end
  return obj
end

-- Commit spots are outlined on the table so the human knows where each rider's card goes.
local function markSpots(st, T, P)
  local lines = {}
  for _,line in ipairs(st.existingLines or {}) do lines[#lines+1] = line end
  local colours = {human={1, 0.85, 0.2}, buddy={0.6, 0.6, 0.6}}
  for _,side in ipairs({'human', 'buddy'}) do
    for _,kind in ipairs(A.KINDS) do
      local c, y = FRT.spots(P, st.teams[side], kind).commit, P.tableY+0.02
      local w, h = 1.3, 1.8
      lines[#lines+1] = {points={{c.x-w, y, c.z-h}, {c.x+w, y, c.z-h}, {c.x+w, y, c.z+h}, {c.x-w, y, c.z+h}, {c.x-w, y, c.z-h}},
        color=colours[side], thickness=side=='human' and 0.12 or 0.06}
    end
  end
  T.lines(lines)
end

-- On-table controls: one button for whatever the human can signal now. Clicks call the global TTSBuddyClick.
function A.controlsXml(st)
  local button = nil
  if st.phase=='setup' then button = {'start', 'Start race with Buddy'}
  elseif st.phase=='placement' and st.engine and st.engine.placing=='human' then button = {'ready', 'My riders are placed'}
  elseif st.phase=='energy' then button = {'reveal', 'My cards are down: reveal'} end
  if not button then return '' end
  local seat = st.seats and st.seats.human
  return '<Panel id="ttsbuddy" width="260" height="56" rectAlignment="LowerRight" offsetXY="-20 120"'..(seat and (' visibility="'..seat..'"') or '')..'>'
    ..'<Button id="'..button[1]..'" onClick="TTSBuddyClick" fontSize="18">'..button[2]..'</Button></Panel>'
end
local function refreshControls(st, T)
  local xml = A.controlsXml(st)
  if xml~=st.controls then st.controls = xml; T.ui(xml) end
end

-- Race steps ----------------------------------------------------------------------------------------------------------
function A.start(st, T, P)
  if st.phase=='finished' then return false, 'This race is over. To race again, load the table again from the Workshop, then press Start.' end
  if st.phase~='setup' then return false, 'The race has already started.' end
  local problems = FRT.check(P, T)
  if #problems>0 then return attention(st, T, "This table doesn't match the Flamme Rouge profile, so Buddy can't race on it: "..problems[1]) end
  local host = T.host()
  if not host or not P.seatTeam[host] then
    return attention(st, T, 'You are sitting at '..(host or 'no seat')..', which has no place on this table. Sit at Blue, Red, Brown or Green, then press Start again.')
  end
  local transforms = {}
  for i,tile in ipairs(P.tiles) do transforms[i] = T.transform(T.get(tile.guid)) end
  st.seats = {human=host, buddy=P.opposite[host]}
  st.teams = {human=P.seatTeam[host], buddy=P.seatTeam[st.seats.buddy]}
  st.squares = FRT.squares(P, transforms)
  st.matchId = string.format('fr-%d-%d', math.floor(os.time()), math.random(100000, 999999))
  st.engine = FR.new{track=FR.avenueCorsoPaseo().track, matchId=st.matchId, first='human', physical=true, shuffle=function() end}
  st.buddy = {committed={}, decks={R={draw=15, recycled={}}, S={draw=15, recycled={}}}}
  for _,kind in ipairs(A.KINDS) do
    local deck = T.get(P.teams[st.teams.buddy][kind].deck) or near(T, FRT.spots(P, st.teams.buddy, kind).deck, 1.4)[1]
    if deck then st.buddy.decks[kind].draw = T.count(deck) end
  end
  st.phase, st.round, st.status, st.note = 'placement', 0, 'running', nil
  st.lastRound, st.winner, st.finishOrder = nil, nil, nil
  st.existingLines = T.existingLines()
  markSpots(st, T, P)
  bump(st)
  say(st, T, 'Race on! You are '..host..' and Buddy is '..st.seats.buddy..'. Put your two riders on the start squares behind the start line, then press Ready.', true)
  return true
end

function A.ready(st, T, P)
  if st.phase~='placement' or st.engine.placing~='human' then return false, 'Ready is for when your riders are on the start squares.' end
  local startArea = st.engine.track.startArea
  local order = {}
  for _,kind in ipairs(A.KINDS) do
    local obj = T.get(figurine(st, P, 'human-'..kind))
    local pos, d = obj and T.position(obj), nil
    if pos then d = select(3, FRT.nearestStart(st.squares, startArea, pos, {}, A.START_REACH)) end
    if not d then return attention(st, T, 'Your '..A.RIDER[kind].." isn't on a start square. Put it on one of the "..startArea..' squares behind the start line, then press Ready again.', 'placement') end
    order[#order+1] = {kind=kind, pos=pos, d=d}
  end
  table.sort(order, function(a, b) return a.d<b.d end)
  local taken, chosen = {}, {}
  for _,o in ipairs(order) do
    local sq, lane = FRT.nearestStart(st.squares, startArea, o.pos, taken, A.START_REACH)
    if not sq then return attention(st, T, 'Your riders are too close together. Give each one its own lane, then press Ready again.', 'placement') end
    taken[sq..':'..lane] = true
    chosen[#chosen+1] = {kind=o.kind, sq=sq, lane=lane}
  end
  for _,c in ipairs(chosen) do
    FR.place(st.engine, 'human', c.kind, c.sq, c.lane)
    placeFigurine(st, T, P, 'human-'..c.kind, c.sq, c.lane)
  end
  settleStatus(st); bump(st)
  say(st, T, 'Your riders are on the start line. Buddy is placing its riders.')
  return true
end

local function beginRound(st, T)
  st.phase, st.round = 'energy', st.engine.round
  st.buddy.committed, st.buddy.hand = {}, nil
  say(st, T, 'Round '..st.round..'. Draw four cards for each rider and put one face down on its marked spot.', true)
end

local function place(st, T, P, action)
  FR.place(st.engine, 'buddy', action.rider, action.square)
  local r = st.engine.riders['buddy-'..action.rider]
  placeFigurine(st, T, P, 'buddy-'..action.rider, r.pos, r.lane)
  say(st, T, "Buddy puts its "..A.RIDER[action.rider]..' on square '..r.pos..'.')
  if st.engine.phase=='energy' then beginRound(st, T) end
end

-- Buddy draws four of its own cards into its hand zone, reshuffling its recycled cards when the deck runs out.
-- Returns the new deck (group() hands it back at once, seen live), or nil when there is nothing to reshuffle.
local function reshuffle(st, T, P, kind, spots)
  local pile = near(T, spots.recycle, 1.4)
  if #pile==0 then return nil end
  local deck = T.group(pile)
  T.place(deck, lift(spots.deck, P.tableY+0.3), facing(P, st.teams.buddy), true, false)
  T.shuffle(deck)
  local d = st.buddy.decks[kind]
  d.draw, d.recycled = d.draw+#d.recycled, {}
  say(st, T, "Buddy shuffles its "..A.RIDER[kind].." recycled cards to make a new deck.")
  return deck
end

local function draw(st, T, P, kind)
  local spots, seat = FRT.spots(P, st.teams.buddy, kind), st.seats.buddy
  local hand = T.hand(seat) or P.hands[seat]
  local cards, d = {}, st.buddy.decks[kind]
  local reshuffled = false
  local pile = near(T, spots.deck, 1.4)[1]
  while #cards<4 do
    if not pile then
      if reshuffled then break end
      reshuffled = true
      pile = reshuffle(st, T, P, kind, spots)
      if not pile then break end
    end
    local slot = {x=hand.x+(#cards-1.5)*2.4, y=hand.y, z=hand.z}
    local card = nil
    card, pile = T.takeTop(pile, slot, hand.rotY, false)
    local id = T.cardId(card)
    if not FRT.belongs(P, id, st.teams.buddy, kind) then
      return attention(st, T, "Buddy drew a card that isn't from its "..A.RIDER[kind]..' deck. Please check the deck next to Buddy.')
    end
    cards[#cards+1] = {guid=T.guid(card), value=FRT.cardValue(P, id)}
    d.draw = math.max(0, d.draw-1)
  end
  if #cards==0 then
    -- No cards left at all: an exhaustion card keeps the rider going, as in the rules engine.
    local ex = near(T, P.exhaustion[kind].pos, 1.4)[1]
    if ex then
      local card = T.takeTop(ex, {x=hand.x, y=hand.y, z=hand.z}, hand.rotY, false)
      cards[1] = {guid=T.guid(card), value=FR.EXHAUSTION}
    end
  end
  if #cards==0 then return attention(st, T, "Buddy has no "..A.RIDER[kind]..' cards left to draw.') end
  st.buddy.hand = {rider=kind, cards=cards}
  say(st, T, 'Buddy draws '..#cards..' cards for its '..A.RIDER[kind]..'.')
  return true
end

local function commit(st, T, P, slot)
  local hand = st.buddy.hand
  local kind = hand.rider
  local spots, rotY = FRT.spots(P, st.teams.buddy, kind), facing(P, st.teams.buddy)
  local chosen = hand.cards[slot]
  local d = st.buddy.decks[kind]
  local stack = 0
  -- Instant moves: a hand zone keeps re-laying out its cards, so a smooth move never leaves the hand (seen live).
  for i,c in ipairs(hand.cards) do
    local obj = T.get(c.guid)
    if i==slot then
      if obj then T.place(obj, lift(spots.commit, P.tableY+0.3), rotY, true, false) end
    else
      stack = stack+1
      if obj then T.place(obj, lift(spots.recycle, P.tableY+0.2+0.1*stack), rotY, false, false) end
      d.recycled[#d.recycled+1] = c.value
    end
  end
  st.buddy.committed[kind] = {guid=chosen.guid, value=chosen.value}
  st.buddy.hand = nil
  say(st, T, "Buddy puts a card face down for its "..A.RIDER[kind]..'.')
end

local function revealText(st, values)
  local parts = {}
  for _,id in ipairs({'human-R', 'human-S', 'buddy-R', 'buddy-S'}) do parts[#parts+1] = riderName(id)..' '..values[id] end
  return 'Round '..st.round..' cards: '..table.concat(parts, ', ')..'.'
end

function A.reveal(st, T, P)
  if st.phase~='energy' then return false, 'There are no cards to reveal right now.' end
  if st.buddy.hand or not (st.buddy.committed.R and st.buddy.committed.S) then return false, 'Buddy is still choosing its cards.' end
  local cards = {}
  for _,kind in ipairs(A.KINDS) do
    local card, why = humanCard(st, T, P, kind)
    if not card then return attention(st, T, why..' Then press Reveal again.', 'reveal') end
    cards['human-'..kind] = card
  end
  for _,kind in ipairs(A.KINDS) do
    local card, why = buddyCard(st, T, P, kind)
    if not card then return attention(st, T, why, 'reveal') end
    cards['buddy-'..kind] = card
  end
  -- This is the reveal, so the human's cards may now be read: each must come from that rider's own deck. A card
  -- from another deck needs a person, and nothing is turned over.
  local ids = {}
  for _,kind in ipairs(A.KINDS) do
    local card = cards['human-'..kind]
    ids['human-'..kind] = T.cardId(card)
    if not FRT.belongs(P, ids['human-'..kind], st.teams.human, kind) then
      st.wrongCard = T.guid(card)
      return attention(st, T, wrongDeck(kind)..' Then press Reveal again.', 'reveal')
    end
  end
  st.wrongCard = nil
  -- Everything checks out: turn all four over and play the values.
  local values, played = {}, {}
  for _,id in ipairs(FR.riderIds) do
    local card = cards[id]
    if T.faceDown(card) then T.flip(card) end
    values[id] = FRT.cardValue(P, ids[id] or T.cardId(card))
    local side = string.match(id, '^(%a+)')
    played[#played+1] = {guid=T.guid(card), team=st.teams[side]}
  end
  if not FR.revealed(st.engine, values) then return attention(st, T, 'Those cards could not be played. Please check the four cards on the commit spots.') end
  settleStatus(st)
  local q = {{kind='say', text=revealText(st, values), loud=true, pause=A.PAUSE.say}}
  local last = st.engine.lastRound
  local after = {}
  for _,m in ipairs(last.moves) do
    q[#q+1] = {kind='move', rider=m.rider, pos=m.to, lane=m.lane, pause=A.PAUSE.move,
      text=capital(riderName(m.rider))..' rides from square '..m.from..' to '..m.to..'.'}
    after[m.rider] = m.to
  end
  if st.engine.phase~='finished' then
    for _,id in ipairs(FR.riderIds) do
      local r = st.engine.riders[id]
      if after[id] and r.pos~=after[id] then
        q[#q+1] = {kind='move', rider=id, pos=r.pos, lane=r.lane, pause=A.PAUSE.slip, text=capital(riderName(id))..' slipstreams up to square '..r.pos..'.'}
      end
    end
    for _,id in ipairs(last.exhausted) do
      q[#q+1] = {kind='exhaust', rider=id, pause=A.PAUSE.exhaust, text=capital(riderName(id))..' has nobody just ahead and takes an exhaustion card.'}
    end
  end
  q[#q+1] = {kind='discard', cards=played, pause=A.PAUSE.discard}
  q[#q+1] = {kind='end'}
  st.queue, st.nextStepAt, st.phase = q, T.now(), 'moving'
  bump(st)
  return true
end

local function finishText(st)
  local names = {}
  for i,id in ipairs(st.engine.finishOrder) do names[i] = riderName(id) end
  local head = st.engine.winner=='human' and 'You win the race!' or 'Buddy wins the race!'
  return head..' Finishing order: '..table.concat(names, ', ')..'.'
end

local function runStep(st, T, P, step)
  if step.kind=='say' then say(st, T, step.text, step.loud)
  elseif step.kind=='move' then
    placeFigurine(st, T, P, step.rider, step.pos, step.lane); say(st, T, step.text)
  elseif step.kind=='exhaust' then
    local side, kind = string.match(step.rider, '^(%a+)%-(%a)$')
    local team = st.teams[side]
    local pile = near(T, P.exhaustion[kind].pos, 1.4)[1]
    local spot = FRT.spots(P, team, kind).recycle
    if pile then T.takeTop(pile, lift(spot, P.tableY+1), facing(P, team), false) end
    if side=='buddy' then table.insert(st.buddy.decks[kind].recycled, FR.EXHAUSTION) end
    say(st, T, step.text)
  elseif step.kind=='discard' then
    local stacks = {}
    for _,c in ipairs(step.cards) do
      local obj = T.get(c.guid)
      stacks[c.team] = (stacks[c.team] or 0)+1
      if obj then T.place(obj, lift(P.teams[c.team].discard, P.tableY+0.2+0.1*stacks[c.team]), facing(P, c.team), false, true) end
    end
  elseif step.kind=='end' then
    for _,id in ipairs(FR.riderIds) do
      local r = st.engine.riders[id]
      placeFigurine(st, T, P, id, r.pos, r.lane)
    end
    st.lastRound = st.engine.lastRound
    if st.engine.phase=='finished' then
      st.phase, st.winner, st.finishOrder = 'finished', st.engine.winner, st.engine.finishOrder
      say(st, T, finishText(st), true)
    else
      beginRound(st, T)
    end
    bump(st)
  end
end

-- Clears a placement or reveal problem once the human has put the table right.
local function startPositions(st, T, P)
  for _,kind in ipairs(A.KINDS) do
    local obj = T.get(figurine(st, P, 'human-'..kind))
    if not obj or not FRT.nearestStart(st.squares, st.engine.track.startArea, T.position(obj), {}, A.START_REACH) then return false end
  end
  return true
end
local function recheck(st, T, P)
  if st.status~='attention' then return end
  local fixed = false
  if st.attentionKind=='placement' then fixed = startPositions(st, T, P)
  elseif st.attentionKind=='reveal' then
    local human = {humanCard(st, T, P, 'R'), humanCard(st, T, P, 'S')}
    fixed = human[1]~=nil and human[2]~=nil and buddyCard(st, T, P, 'R')~=nil and buddyCard(st, T, P, 'S')~=nil
    -- A card the reveal found in the wrong deck keeps the note up until it has gone.
    for _,card in ipairs(human) do if st.wrongCard and T.guid(card)==st.wrongCard then fixed = false end end
  end
  if fixed then settleStatus(st); bump(st) end
end

-- Runs any race steps that are due. Called on every request and, where TTS allows it, by a timer.
function A.tick(st, T, P)
  if st.status=='paused' then return end
  recheck(st, T, P)
  local now = T.now()
  while #st.queue>0 and now>=st.nextStepAt do
    local step = table.remove(st.queue, 1)
    runStep(st, T, P, step)
    st.nextStepAt = now+(step.pause or 0)
  end
  if #st.queue>0 then T.later(function() if TTSBuddy and TTSBuddy.tick then TTSBuddy.tick() end end, math.max(0.05, st.nextStepAt-now)) end
  -- Figurines are placed from engine positions and put back if nudged.
  if st.phase=='energy' and #st.queue==0 then
    for _,id in ipairs(FR.riderIds) do
      local r = st.engine.riders[id]
      local obj = T.get(figurine(st, P, id))
      local point = lanePoint(st, r.pos, r.lane)
      if obj and point and T.settled(obj) and G.distance(T.position(obj), point)>A.NUDGE then placeFigurine(st, T, P, id, r.pos, r.lane) end
    end
  end
  refreshControls(st, T)
end

-- The view ------------------------------------------------------------------------------------------------------------
local function waitingFor(st)
  if st.phase=='setup' then return 'start' end
  if st.phase=='placement' then return st.engine.placing=='human' and 'human-placement' or 'buddy' end
  if st.phase=='moving' then return 'table' end
  if st.phase=='finished' then return 'nothing' end
  if st.buddy.hand or not (st.buddy.committed.R and st.buddy.committed.S) then return 'buddy' end
  return 'human-cards'
end

function A.legalActions(st)
  local out = J.array({})
  if st.status~='running' or #st.queue>0 then return out end
  local rev = tostring(st.revision)
  if st.phase=='placement' and st.engine.placing=='buddy' then
    for _,a in ipairs(FR.legal(st.engine, 'buddy')) do
      out[#out+1] = {id=rev..':place:'..a.rider..':'..a.square, type='place', rider=a.rider, square=a.square}
    end
  elseif st.phase=='energy' then
    local hand = st.buddy.hand
    if hand then
      for i,c in ipairs(hand.cards) do out[#out+1] = {id=rev..':commit:'..i, type='commit', rider=hand.rider, slot=i, card=c.value} end
    else
      for _,kind in ipairs(A.KINDS) do
        if not st.buddy.committed[kind] then out[#out+1] = {id=rev..':draw:'..kind, type='draw', rider=kind} end
      end
    end
  end
  return out
end

local function note(st, committed)
  if st.status=='attention' then return st.note end
  if st.status=='paused' then return 'Buddy is paused. Resume when you are ready to carry on.' end
  local w = waitingFor(st)
  if w=='start' then return 'Sit at Blue, Red, Brown or Green and press Start. Buddy will take the seat across the table.' end
  if w=='human-placement' then return 'Put your two riders on the start squares behind the start line, then press Ready.' end
  if w=='table' then return 'The riders are moving.' end
  if w=='nothing' then return 'The race is over. '..finishText(st) end
  if st.phase=='placement' then return 'Buddy is placing its riders.' end
  if w=='buddy' then return 'Round '..st.round..'. Buddy is choosing its cards. Draw four for each of your riders and put one face down on its marked spot.' end
  if committed.R and committed.S then return 'All four cards are down. Press Reveal when you are ready.' end
  return "Round "..st.round..". Buddy's cards are down. Put one card face down on each of your marked spots, then press Reveal."
end

function A.view(st, T, P)
  local riders, committed = J.array({}), {R=false, S=false}
  local track = FR.avenueCorsoPaseo().track
  for _,id in ipairs(FR.riderIds) do
    local side, kind = string.match(id, '^(%a+)%-(%a)$')
    local r = st.engine and st.engine.riders[id] or {pos=0, lane=0}
    riders[#riders+1] = {id=id, team=side, kind=kind, pos=r.pos, lane=r.lane}
  end
  if st.phase=='energy' then
    for _,kind in ipairs(A.KINDS) do committed[kind] = humanCard(st, T, P, kind)~=nil end
  end
  local you = {committed={R=J.null, S=J.null}, decks={R=J.null, S=J.null}}
  if st.buddy then
    for _,kind in ipairs(A.KINDS) do
      local c = st.buddy.committed[kind]
      if c then you.committed[kind] = c.value end
      local d = st.buddy.decks[kind]
      local recycled = J.array({})
      for i,v in ipairs(d.recycled) do recycled[i] = v end
      you.decks[kind] = {draw=d.draw, recycled=recycled}
    end
    if st.buddy.hand then
      local cards = J.array({})
      for i,c in ipairs(st.buddy.hand.cards) do cards[i] = c.value end
      you.hand = {rider=st.buddy.hand.rider, cards=cards}
    end
  end
  local lastRound = J.null
  if st.lastRound then
    local moves = J.array({})
    for i,m in ipairs(st.lastRound.moves) do moves[i] = {rider=m.rider, card=m.card, from=m.from, to=m.to, lane=m.lane} end
    local exhausted = J.array({})
    for i,id in ipairs(st.lastRound.exhausted or {}) do exhausted[i] = id end
    lastRound = {round=st.lastRound.round, moves=moves, exhausted=exhausted}
  end
  local announcements = J.array({})
  for i,a in ipairs(st.announcements) do announcements[i] = {seq=a.seq, text=a.text} end
  local finishOrder = J.null
  if st.finishOrder then finishOrder = J.array({}); for i,id in ipairs(st.finishOrder) do finishOrder[i] = id end end
  return {game='flamme-rouge', matchId=st.matchId or '', revision=st.revision, phase=st.phase, status=st.status,
    busy=#st.queue>0, round=st.round, waitingFor=waitingFor(st), note=note(st, committed),
    seats=st.seats and {human=st.seats.human, buddy=st.seats.buddy} or J.null,
    track={length=track.length, startArea=track.startArea, finishLine=track.finishLine},
    riders=riders, humanCommitted=committed, you=you, legalActions=A.legalActions(st), lastRound=lastRound,
    announcements=announcements, winner=st.winner or J.null, finishOrder=finishOrder}
end

-- Requests ------------------------------------------------------------------------------------------------------------
local function outcome(st, ok, reason)
  return {result=ok and 'applied' or 'rejected', reason=reason or '', revision=st.revision}
end

function A.act(st, T, P, req)
  A.tick(st, T, P)
  if st.status~='running' then return outcome(st, false, 'Buddy is not running right now.') end
  if #st.queue>0 then return outcome(st, false, 'The riders are still moving.') end
  if not st.matchId or req.matchId~=st.matchId then return outcome(st, false, 'That is not the current race.') end
  if req.revision~=st.revision then return outcome(st, false, 'The table has changed since that view.') end
  local action = nil
  for _,a in ipairs(A.legalActions(st)) do if a.id==req.actionId then action = a end end
  if not action then return outcome(st, false, 'That is not one of the moves Buddy can make now.') end
  local ok, reason = true, nil
  if action.type=='place' then place(st, T, P, action)
  elseif action.type=='draw' then ok, reason = draw(st, T, P, action.rider)
  elseif action.type=='commit' then commit(st, T, P, action.slot) end
  if ok then bump(st) end
  A.tick(st, T, P)
  return outcome(st, ok, reason)
end

function A.control(st, T, P, req)
  A.tick(st, T, P)
  local command = req.command
  local ok, reason = nil, nil
  if command=='pause' then
    if st.status=='paused' then ok, reason = false, 'Buddy is already paused.'
    else st.resumeStatus = st.status; st.status = 'paused'; bump(st); say(st, T, 'Buddy is paused.'); ok = true end
  elseif command=='resume' then
    if st.status=='running' then ok, reason = false, 'Buddy is already running.'
    else st.status, st.note = 'running', nil; st.nextStepAt = T.now(); bump(st); say(st, T, 'Buddy carries on.'); ok = true end
  elseif st.status=='paused' then ok, reason = false, 'Buddy is paused. Resume first.'
  elseif #st.queue>0 then ok, reason = false, 'The riders are still moving.'
  elseif command=='start' then ok, reason = A.start(st, T, P)
  elseif command=='ready' then ok, reason = A.ready(st, T, P)
  elseif command=='reveal' then ok, reason = A.reveal(st, T, P)
  else ok, reason = false, 'Unknown command: '..tostring(command) end
  A.tick(st, T, P)
  return outcome(st, ok, reason)
end

-- A click on the on-table button. Only the human's seat may use it (or the host before the race starts).
function A.click(st, T, P, colour, command)
  local allowed = st.seats and st.seats.human or T.host()
  if colour~=allowed then say(st, T, 'That button is for '..tostring(allowed)..'.'); return outcome(st, false, 'Wrong seat.') end
  local res = A.control(st, T, P, {command=command})
  if res.result=='rejected' and type(res.reason)=='string' and st.status~='attention' then say(st, T, res.reason) end
  return res
end

function A.hello(st, T, P)
  local problems, found, total = FRT.check(P, T)
  local list = J.array({})
  for i,p in ipairs(problems) do list[i] = p end
  return {agent=A.VERSION, game=found*2>=total and 'flamme-rouge' or 'unknown', table={matched=#problems==0, problems=list}}
end

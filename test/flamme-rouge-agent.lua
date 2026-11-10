-- The Flamme Rouge table agent, end to end against a fake TTS table built from the profile (original fixtures).
-- arg[1] is the agent bundle: src/run-lua.js joins the files in tts/flamme-rouge/agent-files.json with newlines,
-- exactly as Buddy's Node host does, so these tests load the same single chunk the game receives.
local bundle = assert(arg and arg[1], 'run this through src/run-lua.js, which builds the agent bundle')
dofile(bundle)
dofile('test/fake-tts.lua')
local J, P, FRT, A = Workshop.json, FlammeRougeProfile, FlammeRougeTable, FlammeRougeAgent
os.time = function() return 1794310000.63625 end -- MoonSharp's os.time() has a fraction (seen live)
local function eq(a,b,label) assert(a==b,(label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function has(text, part, label) assert(type(text)=='string' and string.find(text, part, 1, true), (label or 'text')..': "'..tostring(text)..'" lacks "'..part..'"') end
local squares = FRT.squares(P, FRT.profileTransforms(P))
local requests = 0

local W
local function fresh(opts)
  W = FakeTTS.flammeRouge(P, opts)
  W.install()
  TTSBuddy.state = A.newState()
  math.randomseed(7)
  return W
end
local function call(req) W.frame(); local text = TTSBuddy.handle(J.encode(req)); return J.decode(text), text end
local function view() return call{op='view', protocol=1} end
local function control(command, id) requests = requests+1; return call{op='control', protocol=1, requestId=id or ('c'..requests), command=command} end
local function act(v, actionId, id) requests = requests+1; return call{op='act', protocol=1, requestId=id or ('a'..requests), matchId=v.matchId, revision=v.revision, actionId=actionId} end
local function action(v, kind, field, value)
  for _,a in ipairs(v.legalActions or {}) do if a.type==kind and (field==nil or a[field]==value) then return a end end
end
local function obj(guid) return W.byGuid[guid] end
local function moveTo(guid, point, dx, dz) obj(guid).setPosition({x=point.x+(dx or 0), y=1.2, z=point.z+(dz or 0)}) end
local function at(point, kind) return W.at(point.x, point.z, 1.0, kind) end
local function onPoint(guid, point) local p = obj(guid).pos; return math.abs(p.x-point.x)<1e-6 and math.abs(p.z-point.z)<1e-6 end
local function said(part) for _,s in ipairs(W.said) do if string.find(s.text, part, 1, true) then return s end end end
local function settle()
  for _=1,60 do local v = view(); if not v.busy then return v end; W.advance(1) end
  error('the riders never stopped moving')
end

-- The human (Red) draws n cards from their deck into their hand, and puts a card face down on a commit spot.
local function humanDraw(team, kind, n)
  local spot = FRT.spots(P, team, kind).deck
  local hand, cards = P.hands.Red, {}
  for i=1,n do
    local pile = W.at(spot.x, spot.z, 1.4)[1]
    if pile.type=='Deck' then cards[i] = pile.takeObject({position={x=hand.x+i, y=hand.y, z=hand.z}})
    else pile.setPosition({x=hand.x+i, y=hand.y, z=hand.z}); cards[i] = pile end
  end
  return cards
end
local function humanCommit(card, team, kind, faceUp)
  local spot = FRT.spots(P, team, kind).commit
  card.setPosition({x=spot.x+0.1, y=1.3, z=spot.z-0.1}); card.setRotation({x=0, y=0, z=faceUp and 0 or 180})
end
local function pick(cards, id) for i,c in ipairs(cards) do if c.cardId==id then return table.remove(cards, i) end end error('no card '..id) end

-- Start, place the human's riders, let Buddy place, and arrive at round 1.
local function toEnergy()
  assert(control('start').result=='applied')
  moveTo(P.teams.red.R.figurine, squares[4].lanes[1], 0.3, 0.2)
  moveTo(P.teams.red.S.figurine, squares[2].lanes[2], -0.2, 0.1)
  assert(control('ready').result=='applied')
  local v = view()
  assert(act(v, action(v, 'place', 'square', 5).id).result=='applied')
  v = view()
  assert(act(v, action(v, 'place', 'square', 3).id).result=='applied')
  return view()
end

-- hello recognises the table, and the agent loads as one chunk.
fresh()
local hello = call{op='hello', protocol=1, callId='h1'}
assert(hello.ok and hello.protocol==1 and hello.callId=='h1')
eq(hello.game, 'flamme-rouge'); eq(hello.table.matched, true); eq(#hello.table.problems, 0); has(hello.agent, 'flamme-rouge-agent')
obj('098542').destruct(); obj('f9f35d').setPosition({x=9.79, y=1.06, z=8.35})
hello = call{op='hello', protocol=1}
eq(hello.table.matched, false); eq(hello.game, 'flamme-rouge', 'a damaged table is still this game')
has(table.concat(hello.table.problems, ' | '), 'Track tile K (098542) is missing.')
has(table.concat(hello.table.problems, ' | '), 'Track tile B is 2.0 units from where the profile expects it.')
-- A deck that was emptied and reshuffled comes back with a new GUID (TTS can't set one), so a pile on the deck
-- spot stands in for it. Nothing is read from it.
fresh()
local oldDeck = obj('cc656c'); local spotPos = oldDeck.getPosition(); oldDeck.destruct()
W.make{type='Deck', cards={115,116,117}, pos=spotPos, rot={x=0, y=0, z=180}}
W.reads = {}
hello = call{op='hello', protocol=1}
eq(hello.table.matched, true, 'a rebuilt deck on its spot counts'); eq(#W.reads, 0, 'without reading it')
W.at(spotPos.x, spotPos.z, 1.4)[1].destruct()
hello = call{op='hello', protocol=1}
eq(hello.table.matched, false); has(table.concat(hello.table.problems, ' | '), 'Red Rouleur deck (cc656c) is missing.')
FakeTTS.new({}).install()
hello = call{op='hello', protocol=1}
eq(hello.game, 'unknown', 'a table without the profile objects is unknown'); eq(hello.table.matched, false)
print('Table agent hello tests passed')

-- Protocol envelope: JSON in and out, protocol 1, callId echoed, requestId required where the table changes.
fresh()
local bad = call{op='view', protocol=2}; eq(bad.ok, false)
eq(J.decode(TTSBuddy.handle('not json')).ok, false)
eq(call{op='fly', protocol=1}.ok, false)
local noId = call{op='act', protocol=1, actionId='x'}; eq(noId.ok, false); has(noId.error, 'requestId')
local v0, text0 = call{op='view', protocol=1, callId=42}
eq(v0.callId, 42); eq(v0.ok, true); eq(v0.phase, 'setup'); eq(v0.status, 'running'); eq(v0.waitingFor, 'start')
eq(v0.busy, false); eq(v0.round, 0); eq(v0.matchId, '', 'no match yet'); eq(v0.seats, nil); eq(#v0.legalActions, 0)
eq(type(v0.you), 'table', 'you is always an object'); eq(v0.you.hand, nil)
has(text0, '"you":{"committed":{"R":null,"S":null},"decks":{"R":null,"S":null}}')
local refused = control('ready'); eq(refused.result, 'rejected'); eq(type(refused.reason), 'string')
eq(v0.track.length, 78); eq(v0.track.startArea, 5); eq(v0.track.finishLine, 73)
eq(#v0.riders, 4); eq(v0.riders[1].id, 'human-R'); eq(v0.riders[1].pos, 0)
has(text0, '"legalActions":[]'); has(text0, '"winner":null'); has(text0, '"seats":null')
has(W.xml, 'onClick="TTSBuddyClick"'); has(W.xml, 'Start race')
-- TTSBuddy.handle never raises: a failure anywhere, even while writing the reply, comes back as ok:false.
local realHello = A.hello
A.hello = function() error('boom') end
local failed = call{op='hello', protocol=1, callId='e1'}; eq(failed.ok, false); eq(failed.callId, 'e1'); has(failed.error, 'boom')
A.hello = function() return {bad=function() end} end
local okCall, raw = pcall(TTSBuddy.handle, J.encode({op='hello', protocol=1, callId='e2'}))
assert(okCall, 'handle raised: '..tostring(raw))
local unwritable = J.decode(raw); eq(unwritable.ok, false); eq(unwritable.callId, 'e2'); eq(unwritable.protocol, 1)
assert(pcall(TTSBuddy.handle, nil) and J.decode(TTSBuddy.handle(nil)).ok==false, 'a missing request is an error reply')
A.hello = realHello
print('Table agent protocol tests passed')

-- Seats: the human is the host's colour and Buddy sits across. A colour with no seat needs attention.
fresh{players={{color='White', host=true}}}
local r = control('start')
eq(r.result, 'rejected'); local v = view()
eq(v.status, 'attention'); eq(v.phase, 'setup'); has(v.note, 'White'); has(v.note, 'no place on this table')
W.players[1].color = 'Blue'
eq(control('start').result, 'applied'); v = view()
eq(v.status, 'running'); eq(v.seats.human, 'Blue'); eq(v.seats.buddy, 'Brown')
print('Table agent seat tests passed')

-- The race: start, placement, Buddy's cards, the human's commit spots, reveal and moving.
fresh()
r = control('start', 's1'); eq(r.result, 'applied'); eq(r.reason, '', 'an applied request has an empty reason')
v = view()
eq(v.phase, 'placement'); eq(v.waitingFor, 'human-placement'); eq(v.seats.human, 'Red'); eq(v.seats.buddy, 'Green')
has(v.matchId, 'fr-1794310000-'); assert(not string.find(v.matchId, '.', 1, true), 'whole seconds in the match ID')
eq(#W.lines, 4, 'all four commit spots are outlined')
local again = control('start', 's1'); eq(again.result, 'applied'); eq(again.revision, r.revision, 'a repeated request returns the first result')
eq(view().revision, v.revision, 'and does nothing else')
-- Ready before the riders are on the start squares: attention, and nothing changes.
local before = obj(P.teams.red.R.figurine).getPosition()
r = control('ready'); eq(r.result, 'rejected')
v = view(); eq(v.status, 'attention'); has(v.note, "Rouleur isn't on a start square")
eq(v.riders[1].pos, 0); eq(obj(P.teams.red.R.figurine).pos.x, before.x)
eq(#v.legalActions, 0, 'Buddy waits while the human sorts it out')
moveTo(P.teams.red.R.figurine, squares[4].lanes[1], 0.3, 0.2)
moveTo(P.teams.red.S.figurine, squares[2].lanes[2], -0.2, 0.1)
r = control('ready'); eq(r.result, 'applied')
v = view()
eq(v.status, 'running'); eq(v.waitingFor, 'buddy')
eq(v.riders[1].pos, 4); eq(v.riders[1].lane, 1); eq(v.riders[2].pos, 2); eq(v.riders[2].lane, 2)
assert(onPoint(P.teams.red.R.figurine, squares[4].lanes[1]) and onPoint(P.teams.red.S.figurine, squares[2].lanes[2]), 'riders snap onto their lanes')
local place5 = action(v, 'place', 'square', 5)
assert(place5 and string.find(place5.id, '^'..v.revision..':place:'), 'action IDs start with the revision')
eq(act({matchId=v.matchId, revision=v.revision-1}, place5.id).result, 'rejected', 'stale revision')
eq(act(v, v.revision..':place:R:9').result, 'rejected', 'a guessed action')
eq(act({matchId='fr-other', revision=v.revision}, place5.id).result, 'rejected', 'another match')
r = act(v, place5.id, 'p1'); eq(r.result, 'applied')
local repeated = act(v, place5.id, 'p1'); eq(repeated.result, 'applied'); eq(repeated.revision, r.revision)
v = view(); eq(v.riders[3].pos, 5, 'placed once')
assert(onPoint(P.teams.green[place5.rider].figurine, squares[5].lanes[1]))
assert(act(v, action(v, 'place', 'square', 3).id).result=='applied')
v = view()
eq(v.phase, 'energy'); eq(v.round, 1); eq(v.waitingFor, 'buddy'); has(said('Round 1').text, 'face down')
assert(action(v, 'draw', 'rider', 'R') and action(v, 'draw', 'rider', 'S'))
eq(v.humanCommitted.R, false); eq(v.you.committed.R, nil)
-- Buddy draws four of its own cards into its hand zone (Green Rouleur deck: 110, 111, 112, 113 on top).
assert(act(v, action(v, 'draw', 'rider', 'R').id).result=='applied')
v = view()
eq(v.you.hand.rider, 'R'); eq(table.concat(v.you.hand.cards, ','), '3,4,5,6')
eq(#W.handObjects('Green'), 4, 'the cards are in Buddy\'s hand zone')
eq(#v.legalActions, 4); eq(action(v, 'commit', 'slot', 4).card, 6); assert(string.find(action(v, 'commit', 'slot', 4).id, ':commit:4$'))
assert(act(v, action(v, 'commit', 'slot', 4).id).result=='applied')
v = view()
eq(v.you.hand, nil); eq(v.you.committed.R, 6); eq(v.you.decks.R.draw, 11); eq(table.concat(v.you.decks.R.recycled, ','), '3,4,5')
local green = FRT.spots(P, 'green', 'R')
local down = at(green.commit, 'Card'); eq(#down, 1); eq(down[1].is_face_down, true)
eq(#at(green.recycle, 'Card'), 3); eq(at(green.recycle, 'Card')[1].is_face_down, false); eq(#W.handObjects('Green'), 0)
-- The human draws and commits normally. Only a face-down card from the right deck counts.
local hand = humanDraw('red', 'R', 4)
humanCommit(pick(hand, 118), 'red', 'R')
v = view(); eq(v.humanCommitted.R, true); eq(v.humanCommitted.S, false)
eq(control('reveal').result, 'rejected', 'Buddy has not finished choosing'); eq(view().status, 'running')
assert(act(v, action(v, 'draw', 'rider', 'S').id).result=='applied')
v = view(); eq(table.concat(v.you.hand.cards, ','), '2,3,4,5')
assert(act(v, action(v, 'commit', 'slot', 4).id).result=='applied')
v = view(); eq(v.waitingFor, 'human-cards'); has(v.note, 'Reveal')
-- Before the reveal only what anyone at the table can see counts: one face-down card at rest with the right back.
-- The card's data, and so its value, is not read until the reveal.
local rCard = at(FRT.spots(P, 'red', 'R').commit, 'Card')[1]
local function wasRead(card) for _,read in ipairs(W.reads) do if read.guid==card.guid then return true end end return false end
assert(not wasRead(rCard), "the human's face-down card is not read before the reveal")
-- Another team's Sprinteur card has the same back, so it looks right from the table. The reveal catches it.
local stranger = W.make{type='Card', cardId=712, pos={x=0, y=1, z=0}}
humanCommit(stranger, 'red', 'S')
v = view(); eq(v.humanCommitted.S, true, 'a card with the right back looks right from the table')
assert(not wasRead(stranger) and not wasRead(rCard), 'still nothing read')
r = control('reveal'); eq(r.result, 'rejected')
v = view(); eq(v.status, 'attention'); has(v.note, "isn't one of your Sprinteur's cards")
eq(stranger.is_face_down, true); eq(rCard.is_face_down, true, 'nothing is turned over'); eq(v.round, 1)
eq(view().status, 'attention', 'the note stays while that card is on the spot')
stranger.destruct()
eq(view().humanCommitted.S, false, 'the spot is empty again, so the note stays until a proper card is down')
local wrong = pick(hand, 115)
humanCommit(wrong, 'red', 'S')
v = view(); eq(v.humanCommitted.S, false, 'a Rouleur card on the Sprinteur spot')
humanCommit(wrong, 'red', 'S', true)
eq(view().humanCommitted.S, false, 'face up does not count')
humanCommit(wrong, 'red', 'S')
r = control('reveal'); eq(r.result, 'rejected')
v = view(); eq(v.status, 'attention'); has(v.note, "isn't one of your Sprinteur's cards")
eq(v.round, 1); eq(v.phase, 'energy'); eq(wrong.is_face_down, true, 'nothing is turned over')
eq(at(FRT.spots(P, 'red', 'R').commit, 'Card')[1].is_face_down, true)
wrong.setPosition({x=P.hands.Red.x, y=4, z=P.hands.Red.z})
local sHand = humanDraw('red', 'S', 5)
local sCard = pick(sHand, 719)
humanCommit(sCard, 'red', 'S')
eq(view().status, 'running', 'attention clears once the right card is down')
sCard.held_by_color = 'Red'; eq(view().humanCommitted.S, false, 'a card still in the hand of the player does not count')
sCard.held_by_color = nil
local extra = pick(sHand, 718); humanCommit(extra, 'red', 'S')
eq(view().humanCommitted.S, false, 'two cards on one spot'); extra.setPosition({x=P.hands.Red.x, y=4, z=P.hands.Red.z})
-- Buddy's own card knocked off its spot: attention at reveal, cleared when it is back.
local bCard = at(FRT.spots(P, 'green', 'S').commit, 'Card')[1]
local bHome = bCard.getPosition(); bCard.setPosition({x=bHome.x+3, y=bHome.y, z=bHome.z})
eq(control('reveal').result, 'rejected'); v = view(); eq(v.status, 'attention'); has(v.note, "Buddy's Sprinteur card has been moved off its spot")
bCard.setPosition(bHome)
v = view(); eq(v.status, 'running'); eq(v.humanCommitted.S, true); has(v.note, 'All four cards are down')
local _, fullText = view()
for _,key in ipairs({'ok','protocol','game','matchId','revision','phase','status','busy','round','waitingFor','note','seats','track',
  'riders','humanCommitted','you','legalActions','lastRound','announcements','winner','finishOrder'}) do has(fullText, '"'..key..'":', 'view key') end
r = control('reveal'); eq(r.result, 'applied')
v = view()
eq(v.status, 'running'); eq(v.phase, 'moving'); eq(v.busy, true); eq(v.waitingFor, 'table'); eq(#v.legalActions, 0)
eq(act(v, v.revision..':draw:R').result, 'rejected', 'nothing while the riders move')
-- Round 1: human R 4 + 6 = 10, human S 2 + 9 = 11, Buddy R 5 + 6 = 11, Buddy S 3 + 5 = 8.
v = settle()
eq(v.phase, 'energy'); eq(v.round, 2); eq(v.waitingFor, 'buddy')
eq(#v.lastRound.moves, 4); eq(v.lastRound.round, 1)
local pos = {} for _,rd in ipairs(v.riders) do pos[rd.id] = rd.pos..':'..rd.lane end
eq(pos['buddy-R'], '11:1'); eq(pos['human-S'], '11:2', 'second to square 11 takes the left lane'); eq(pos['human-R'], '10:1'); eq(pos['buddy-S'], '9:1', 'slipstream closes the gap')
for _,rd in ipairs(v.riders) do
  local team = rd.team=='human' and 'red' or 'green'
  assert(onPoint(P.teams[team][rd.kind].figurine, squares[rd.pos].lanes[rd.lane]), rd.id..' figurine on its square')
end
has(said('Round 1 cards').text, 'your Rouleur 6'); assert(said('Round 1 cards').loud)
assert(said('slipstreams up to square 9'), 'slipstream is announced')
eq(table.concat(v.lastRound.exhausted, ','), 'human-S,buddy-R')
eq(#at(FRT.spots(P, 'red', 'S').recycle, 'Card'), 1, 'the human gets an exhaustion card too')
eq(at(FRT.spots(P, 'red', 'S').recycle, 'Card')[1].cardId, 601)
eq(at(FRT.spots(P, 'green', 'R').recycle, 'Card')[1].cardId, 500); eq(table.concat(v.you.decks.R.recycled, ','), '3,4,5,2')
eq(#at(P.teams.red.discard, 'Card'), 2); eq(#at(P.teams.green.discard, 'Card'), 2)
eq(at(P.teams.red.discard, 'Card')[1].is_face_down, false)
eq(#at(FRT.spots(P, 'red', 'R').commit, 'Card'), 0, 'commit spots are clear for round 2')
eq(v.you.committed.R, nil); assert(action(v, 'draw', 'rider', 'R'))
local seqs = {} for i,a in ipairs(v.announcements) do seqs[i] = a.seq end
for i=2,#seqs do assert(seqs[i]==seqs[i-1]+1, 'announcements count up') end
-- A nudged figurine is put back on its square.
moveTo(P.teams.green.R.figurine, squares[11].lanes[1], 2, 0)
view(); assert(onPoint(P.teams.green.R.figurine, squares[11].lanes[1]), 'nudged rider put back')
-- Pause and resume.
eq(control('pause').result, 'applied'); v = view(); eq(v.status, 'paused'); eq(#v.legalActions, 0)
eq(act(v, v.revision..':draw:R').result, 'rejected'); eq(control('reveal').result, 'rejected')
eq(control('resume').result, 'applied'); v = view(); eq(v.status, 'running'); assert(action(v, 'draw', 'rider', 'R'))
-- Loading the agent again keeps the race in progress.
assert(act(v, action(v, 'draw', 'rider', 'R').id).result=='applied')
local _, beforeText = view()
dofile(bundle)
local _, afterText = view()
eq(afterText, beforeText, 'reloading changes nothing')
v = view(); assert(act(v, action(v, 'commit', 'slot', 1).id).result=='applied', 'and play carries on')
print('Table agent race tests passed')

-- Reshuffle: Buddy's deck runs out mid-draw, so its recycled cards become the new deck.
fresh{decks={['green-R']={112, 113}}}
v = toEnergy()
local recycle = FRT.spots(P, 'green', 'R').recycle
for i,id in ipairs({110, 111, 114}) do W.make{type='Card', cardId=id, pos={x=recycle.x, y=1.1+0.1*i, z=recycle.z}} end
TTSBuddy.state.buddy.decks.R.recycled = {3, 4, 7}
eq(v.you.decks.R.draw, 2)
assert(act(v, action(v, 'draw', 'rider', 'R').id).result=='applied')
v = view()
eq(table.concat(v.you.hand.cards, ','), '5,6,7,4'); eq(v.you.decks.R.draw, 1); eq(#v.you.decks.R.recycled, 0)
eq(#at(recycle), 0); eq(at(FRT.spots(P, 'green', 'R').deck)[1].is_face_down, true)
assert(said('shuffles'), 'the reshuffle is announced')
print('Table agent reshuffle tests passed')

-- Finish: the winner and finishing order are announced and the race stops.
fresh()
v = toEnergy()
local e = TTSBuddy.state.engine
e.riders['human-R'].pos, e.riders['human-R'].lane = 70, 1
e.riders['buddy-S'].pos, e.riders['buddy-S'].lane = 69, 1
assert(act(v, action(v, 'draw', 'rider', 'S').id).result=='applied'); v = view()
assert(act(v, action(v, 'commit', 'slot', 4).id).result=='applied'); v = view()
assert(act(v, action(v, 'draw', 'rider', 'R').id).result=='applied'); v = view()
assert(act(v, action(v, 'commit', 'slot', 1).id).result=='applied')
humanCommit(pick(humanDraw('red', 'R', 5), 119), 'red', 'R')
humanCommit(pick(humanDraw('red', 'S', 1), 715), 'red', 'S')
eq(control('reveal').result, 'applied')
v = settle()
eq(v.phase, 'finished'); eq(v.waitingFor, 'nothing'); eq(v.winner, 'human'); eq(#v.legalActions, 0)
eq(table.concat(v.finishOrder, ','), 'human-R,buddy-S,buddy-R,human-S')
local fin = said('You win the race!'); assert(fin and fin.loud); has(fin.text, 'Finishing order: your Rouleur, Buddy\'s Sprinteur')
has(v.note, 'You win the race!')
local again = control('start'); eq(again.result, 'rejected', 'one race per table load'); has(again.reason, 'This race is over')
print('Table agent finish tests passed')

-- Paired hidden state: the view is identical when only the human's hand, deck order or face-down cards differ,
-- and the agent never reads the human's hand or decks.
local function pairedRun(redR, redS, commitR, commitS)
  fresh{decks={['red-R']=redR, ['red-S']=redS}}
  toEnergy()
  local hR = humanDraw('red', 'R', 4)
  local downR = pick(hR, commitR); humanCommit(downR, 'red', 'R')
  local hS = humanDraw('red', 'S', 4)
  local downS = pick(hS, commitS); humanCommit(downS, 'red', 'S')
  local pv = view()
  assert(act(pv, action(pv, 'draw', 'rider', 'R').id).result=='applied'); pv = view()
  assert(act(pv, action(pv, 'commit', 'slot', 2).id).result=='applied')
  local _, text = view()
  for _,read in ipairs(W.reads) do
    assert(read.inHand~='Red', 'read a card in the human\'s hand')
    assert(read.type~='Deck' or (read.guid~=P.teams.red.R.deck and read.guid~=P.teams.red.S.deck), 'read the human\'s deck')
    assert(read.guid~=downR.guid and read.guid~=downS.guid, 'read the human\'s face-down card before the reveal')
  end
  return text
end
local one = pairedRun({115,116,117,118,119,115,116,117,118,119,115,116,117,118,119}, {715,716,717,718,719,715,716,717,718,719,715,716,717,718,719}, 115, 716)
local two = pairedRun({119,119,119,118,118,118,117,117,117,116,116,116,115,115,115}, {719,718,717,716,715,719,718,717,716,715,719,718,717,716,715}, 118, 717)
eq(two, one, 'views differ only by hidden information')
has(one, '"humanCommitted":{"R":true,"S":true}')
print('Table agent paired hidden-state tests passed')

-- On-table button, and timers driving the race without polling where TTS allows them.
fresh{wait=true}
view()
TTSBuddyClick({color='Blue'}, nil, 'start'); eq(view().phase, 'setup', 'only the host can start')
TTSBuddyClick({color='Red'}, nil, 'start'); v = view(); eq(v.phase, 'placement'); has(W.xml, 'My riders are placed'); has(W.xml, 'visibility="Red"')
moveTo(P.teams.red.R.figurine, squares[1].lanes[1]); moveTo(P.teams.red.S.figurine, squares[1].lanes[2])
TTSBuddyClick({color='Red'}, nil, 'ready'); v = view(); eq(v.waitingFor, 'buddy')
assert(act(v, action(v, 'place', 'square', 2).id).result=='applied'); v = view()
assert(act(v, action(v, 'place', 'square', 2).id).result=='applied'); v = view()
has(W.xml, 'reveal')
for _,kind in ipairs({'R', 'S'}) do
  assert(act(v, action(v, 'draw', 'rider', kind).id).result=='applied'); v = view()
  assert(act(v, action(v, 'commit', 'slot', 1).id).result=='applied'); v = view()
end
humanCommit(pick(humanDraw('red', 'R', 1), 115), 'red', 'R')
humanCommit(pick(humanDraw('red', 'S', 1), 715), 'red', 'S')
TTSBuddyClick({color='Red'}, nil, 'reveal')
eq(TTSBuddy.state.phase, 'moving')
for _=1,30 do W.advance(1) end
eq(TTSBuddy.state.phase, 'energy', 'timers finished the round without any polling'); eq(TTSBuddy.state.round, 2)
print('Table agent control tests passed')

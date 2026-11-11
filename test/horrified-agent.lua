-- The Horrified table agent on protocol version 2 (docs/multi-seat.md), tested as the single chunk Buddy's host
-- sends to the game (the bundle from tts/horrified/agent-files.json, passed in by src/run-lua.js) against the fake
-- table in test/fake-horrified.lua.
local bundle = arg and arg[1]
assert(bundle, 'pass the Horrified agent bundle (src/run-lua.js does)')
dofile('test/fake-tts.lua')
dofile('test/fake-horrified.lua')
dofile(bundle)
local J, P, D, A = Workshop.json, HorrifiedProfile, HorrifiedData, HorrifiedAgent
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function has(text, part, label) assert(type(text)=='string' and string.find(text, part, 1, true), (label or 'text')..' should contain '..part..': '..tostring(text)) end

local W
local calls = 0
local biggest = 0 -- the largest response seen, which must stay under 48 KB
local function fresh(opts)
  W = FakeTTS.horrified(P, D, opts)
  W.install()
  TTSBuddy.horrified = A.newState(P)
  return W
end
local function call(req)
  calls = calls+1
  req.protocol = req.protocol or 2
  req.callId = req.callId or calls
  local raw = TTSBuddy.handle(J.encode(req))
  if #raw>biggest then biggest = #raw end
  local res = J.decode(raw)
  W.frame()
  return res
end
local function st() return TTSBuddy.horrified end
local function control(command, extra)
  local req = {op='control', requestId='c'..calls..'-'..command, command=command}
  for k,v in pairs(extra or {}) do req[k] = v end
  return call(req)
end
local function drain() for _=1,400 do if #st().queue==0 then return end W.advance(2); TTSBuddy.tick() end error('the queue never drained') end
local function said(part) for _,s in ipairs(W.said) do if string.find(s.text, part, 1, true) then return true end end return false end
local function near(guid, pos, reach)
  local obj = W.byGuid[guid]
  assert(obj, guid..' is on the table')
  return math.sqrt((obj.pos.x-pos.x)^2+(obj.pos.z-pos.z)^2)<=(reach or 0.7)
end
local function seatsAre(assign) return call{op='seats', assign=assign} end
local function view(seat) return call{op='view', seat=seat} end
local function act(seat, action, v)
  v = v or view(seat)
  return call{op='act', requestId='a'..calls, seat=seat, matchId=v.matchId, revision=v.revision, actionId=action.id}
end
local function find(list, pred) for _,a in ipairs(list) do if pred(a) then return a end end end
local function click(colour, id) TTSBuddyClick({color=colour}, nil, id); W.frame() end

-- hello -----------------------------------------------------------------------------------------------------------
fresh()
local hello = call{op='hello'}
eq(hello.ok, true); eq(hello.game, 'horrified'); eq(hello.agent, A.VERSION); eq(hello.protocol, 2)
eq(#hello.protocols, 1); eq(hello.protocols[1], 2); eq(hello.table.matched, true)
local v1 = call{op='hello', protocol=1}; eq(v1.ok, true, 'hello answers a version 1 client'); eq(v1.protocols[1], 2)
local wrong = call{op='public', protocol=1}; eq(wrong.ok, false); has(wrong.error, 'protocol 2')
eq(call{op='nonsense'}.ok, false)
local bad = J.decode(TTSBuddy.handle('not json')); eq(bad.ok, false)
local okRaise = pcall(TTSBuddy.handle, nil); assert(okRaise, 'never raises')
-- Before unpacking: no board on the table.
fresh(); W.byGuid[P.board.guid].destruct()
local packed = call{op='hello'}
eq(packed.table.matched, false); has(packed.table.problems[1], 'unpack Universal Monsters')
print('Horrified agent hello tests passed')

-- seats -------------------------------------------------------------------------------------------------------------
fresh()
local seats = call{op='seats'}
eq(#seats.seats, 7)
for _,s in ipairs(seats.seats) do eq(s.controller, 'empty'); eq(s.hero, P.seats[s.colour].hero); eq(s.team, 'heroes') end
eq(seatsAre({Blue='person', Red='buddy', Green='buddy'}).result, 'applied')
eq(seatsAre({Blue='robot'}).result, 'rejected'); eq(seatsAre({Teal='buddy'}).result, 'rejected'); eq(seatsAre({White='person'}).result, 'rejected')
local pub = call{op='public'}
eq(pub.phase, 'seating'); eq(#pub.waitingFor, 0)
for _,s in ipairs(pub.seats) do if s.colour=='Blue' then eq(s.controller, 'person') end end
-- On the table: the host cycles a seat with its button; anyone else is told no.
has(W.xml, 'seat:Purple'); has(W.xml, 'Start the game')
assert(not string.find(W.xml, 'globalStartGameU', 1, true), 'the mod\'s own Start Game button is out of the way')
has(st().modXml, 'globalStartGameU', 'the mod\'s panel is kept to put back')
click('Red', 'seat:Purple'); eq(call{op='seats'}.seats[5].controller, 'empty', 'only the host chooses seats')
click('Blue', 'seat:Purple'); click('Blue', 'seat:Purple')
local purple = find(call{op='seats'}.seats, function(s) return s.colour=='Purple' end); eq(purple.controller, 'buddy')
click('Blue', 'seat:Purple')
purple = find(call{op='seats'}.seats, function(s) return s.colour=='Purple' end); eq(purple.controller, 'empty')
click('Blue', 'monsters'); eq(st().preset, 2); click('Blue', 'monsters'); click('Blue', 'monsters'); click('Blue', 'monsters'); click('Blue', 'monsters'); eq(st().preset, 1)
print('Horrified agent seat tests passed')

-- start -------------------------------------------------------------------------------------------------------------
fresh()
eq(control('start').result, 'rejected', 'no seats chosen')
seatsAre({Pink='buddy'}); local solo = control('start'); eq(solo.result, 'rejected'); has(solo.reason, 'Courier')
seatsAre({Pink='empty', Blue='person', Red='buddy', Green='buddy'})
local started = control('start', {seed=11})
eq(started.result, 'applied', 'start: '..tostring(started.reason))
eq(seatsAre({Blue='empty'}).result, 'rejected', 'seats are fixed once started')
eq(control('start').result, 'rejected', 'only once')
pub = call{op='public'}
eq(pub.phase, 'playing'); assert(pub.matchId~='', 'a match id')
eq(pub.turn.seat, 'Red', 'Red sits first clockwise'); eq(pub.turn.step, 'hero'); eq(pub.turn.actionsLeft, 5)
eq(pub.monsters[1], 'dracula'); eq(pub.monsters[2], 'creature')
eq(pub.state.terror, 0); eq(pub.state.frenzy, 'dracula'); eq(pub.state.monsterDeckCount, 30); eq(pub.state.perkDeckCount, 17); eq(pub.state.bagCount, 48)
-- The table follows: heroes at their starts, monsters at theirs, 12 items out at their spots, a Perk face up by every badge.
local HT = HorrifiedTable
assert(near(P.heroes.mayor.figure, HT.heroSpot(P, D, 'mayor', 'Theatre')), 'the Mayor at the Theatre')
assert(near(P.heroes.explorer.figure, HT.heroSpot(P, D, 'explorer', 'Camp')), 'the Explorer at the Camp')
assert(near(P.heroes.scientist.figure, HT.heroSpot(P, D, 'scientist', 'Institute')), 'the Scientist at the Institute')
assert(near(P.monsters.dracula.figure, HT.monsterSpot(P, D, 'dracula', 'Crypt')), 'Dracula at the Crypt')
assert(near(P.monsters.creature.figure, HT.monsterSpot(P, D, 'creature', 'Lagoon')), 'the Creature in the Lagoon')
eq(W.byGuid[P.items.bag.guid].getQuantity(), 48, 'twelve tokens came out of the bag')
local out = 0
for space,list in pairs(st().rules.at) do for _,id in ipairs(list) do out = out+1; assert(near(P.itemTokens[id].guid, HT.itemSpot(P, id)), 'item '..id..' at its spot') end end
eq(out, 12)
eq(W.byGuid[P.decks.perk.guid].getQuantity(), 17, 'three Perks dealt')
for i,colour in ipairs(st().order) do
  local card = st().rules.heroes[i].perks[1]
  local obj = W.byGuid[st().cardGuid[card]]
  assert(obj and not obj.is_face_down, colour..'\'s Perk is out, face up')
  assert(near(obj.guid, HT.besideBadge(Workshop.tts(), P, colour, 1, 1)), colour..'\'s Perk is by the badge')
end
assert(near(P.markers.terror.guid, HT.terrorSpot(P, 0)), 'Terror marker on 0')
assert(near(P.markers.frenzy.guid, HT.matSpot(Workshop.tts(), P, 'dracula', 1)), 'Frenzy marker on Dracula\'s mat')
for n,place in ipairs(D.monsters.dracula.coffins) do local c = HT.spacePos(P, D, place); assert(near(P.monsterTokens.coffins.guids[n], {x=c.x+0.9, z=c.z-0.9}), 'coffin at '..place) end
assert(said('Horrified begins'), 'announced')
print('Horrified agent start tests passed')

-- views, acting and receipts ----------------------------------------------------------------------------------------
local red = view('Red')
eq(red.seat, 'Red'); assert(#red.legalActions>5, 'Red has moves')
local move = find(red.legalActions, function(a) return a.type=='move' and a.to=='North Junction' end)
assert(move, 'Red may move to the North Junction')
assert(find(red.legalActions, function(a) return a.type=='end' end), 'and may end the Hero Phase')
local blue = view('Blue')
for _,a in ipairs(blue.legalActions) do assert(a.type=='perk' or a.type=='pass', 'Blue only has Perks off its turn: '..a.type) end
local waiting = {} for _,w in ipairs(pub.waitingFor) do waiting[w.seat..':'..w.kind] = true end
assert(waiting['Red:turn'], 'Red is waited for'); assert(waiting['Green:perk'] and waiting['Blue:perk'], 'anyone may play a Perk')
eq(act('Blue', blue.legalActions[1], blue).result, 'rejected', 'a person\'s seat is not played through act')
local stale = call{op='act', requestId='stale', seat='Red', matchId=red.matchId, revision=red.revision-1, actionId=move.id}; eq(stale.result, 'rejected')
eq(call{op='act', requestId='wrongmatch', seat='Red', matchId='other', revision=red.revision, actionId=move.id}.result, 'rejected')
local req = {op='act', requestId='move-1', seat='Red', matchId=red.matchId, revision=red.revision, actionId=move.id}
local first = call(req); eq(first.result, 'applied', 'move: '..tostring(first.reason))
eq(st().rules.heroes[1].space, 'North Junction')
assert(near(P.heroes.mayor.figure, HT.heroSpot(P, D, 'mayor', 'North Junction')), 'the Mayor figure followed')
assert(said('Red (Buddy, the Mayor): Move to the North Junction'), 'announced with the seat')
local again = call(req); eq(again.result, 'applied'); eq(again.revision, first.revision, 'a repeated requestId changes nothing')
eq(st().rules.actions, 4)
-- A Green pass holds until the next round.
local green = view('Green')
local pass = find(green.legalActions, function(a) return a.type=='pass' end); assert(pass)
eq(act('Green', pass, green).result, 'applied')
waiting = {} for _,w in ipairs(call{op='public'}.waitingFor) do waiting[w.seat..':'..w.kind] = true end
assert(not waiting['Green:perk'], 'Green passed')
print('Horrified agent act tests passed')

-- consent -----------------------------------------------------------------------------------------------------------
do
  local s = st().rules
  local function give(i, name) local id = HorrifiedActions and nil; for k,t in ipairs(P.itemTokens) do if t.name==name then id = k end end; table.insert(s.heroes[i].items, id); return id end
  s.heroes[2].space = 'North Junction'; s.heroes[3].space = 'North Junction'
  local torch = give(2, 'Torch'); local kite = give(3, 'Kite')
  st().revision = st().revision+1
  red = view('Red')
  local take = find(red.legalActions, function(a) return a.type=='share' and a.from==2 end)
  assert(take, 'Red may ask for Green\'s Torch'); eq(take.needsConsentFrom, 'Green')
  local res = act('Red', take, red); eq(res.result, 'waiting'); has(res.reason, 'Green')
  local w = call{op='public'}.waitingFor; eq(#w, 1); eq(w[1].seat, 'Green'); eq(w[1].kind, 'consent')
  eq(#view('Red').legalActions, 0, 'Red waits for the answer')
  green = view('Green'); eq(green.decision.kind, 'consent')
  local yes = find(green.legalActions, function(a) return a.answer=='yes' end)
  eq(act('Green', yes, green).result, 'applied')
  eq(s.heroes[1].items[#s.heroes[1].items], torch, 'the Torch went to the Mayor')
  -- From a person: Blue sees yes and no on the table.
  red = view('Red')
  take = find(red.legalActions, function(a) return a.type=='share' and a.from==3 end)
  eq(take.needsConsentFrom, 'Blue')
  eq(act('Red', take, red).result, 'waiting')
  has(W.xml, 'Blue|yes'); has(W.xml, 'Blue|no')
  click('Red', 'Blue|yes'); eq(st().pending.seat, 'Blue', 'only Blue answers for Blue')
  click('Blue', 'Blue|no')
  eq(st().pending, nil); eq(s.heroes[3].items[1], kite, 'Blue kept the Kite'); assert(said('Blue says no'))
  -- And by command from the Buddy window.
  red = view('Red'); take = find(red.legalActions, function(a) return a.type=='share' and a.from==3 end)
  eq(act('Red', take, red).result, 'waiting')
  eq(control('yes', {seat='Green'}).result, 'rejected', 'not Green\'s question')
  eq(control('yes', {seat='Blue'}).result, 'applied')
  eq(#s.heroes[3].items, 0, 'Blue agreed this time')
end
print('Horrified agent consent tests passed')

-- Monster Phase: dice, a card on the discard, a choice asked of the seat that is hit ---------------------------------
do
  local s = st().rules
  s.monsterDeck[1], s.monsterDeck[2] = 10809, s.monsterDeck[1] -- Renfield at the Docks; Dracula and the Frenzied strike
  s.monsters.dracula.space = 'North Junction'
  local realRandom = math.random
  math.random = function(a, b) if a==6 then return 1 end return realRandom(a, b) end -- every die a hit
  red = view('Red')
  local stop = find(red.legalActions, function(a) return a.type=='end' end)
  eq(act('Red', stop, red).result, 'applied')
  local p = st().pending
  assert(p and p.kind=='decision', 'a choice is waiting')
  eq(p.seat, 'Red', 'the current player chooses who Dracula attacks')
  red = view('Red'); eq(red.decision.kind, 'decision'); eq(#red.decision.options, 3, 'three Heroes in his space')
  eq(act('Red', red.legalActions[1], red).result, 'applied')
  p = st().pending
  assert(p and p.seat=='Red', 'then the Mayor, hit twice with items, chooses whether to block')
  red = view('Red')
  eq(act('Red', red.legalActions[1], red).result, 'applied')
  -- The second strike is the Frenzied Dracula again: he attacks once more.
  for _=1,4 do
    p = st().pending
    if not p then break end
    local v = view(p.seat)
    if p.seat=='Blue' then click('Blue', 'Blue|opt:1') else act(p.seat, v.legalActions[1], v) end
  end
  math.random = realRandom
  eq(st().pending, nil)
  assert(#st().queue>0, 'steps queued'); eq(call{op='public'}.busy, true)
  drain()
  eq(W.byGuid[P.dice.guids[1]].face, 'Hit', 'the mod\'s dice show the roll')
  assert(near(st().cardGuid[10809], P.spots.monsterDiscard, 0.5), 'the Monster card is on its discard, face up')
  assert(not W.byGuid[st().cardGuid[10809]].is_face_down)
  assert(said('Monster card'), 'the card announced'); assert(said('Dracula attacks'), 'the attack announced')
  eq(call{op='public'}.turn.seat, 'Green', 'Green\'s turn next')
end
print('Horrified agent Monster Phase tests passed')

-- A person's turn: moving pieces and pressing Done -------------------------------------------------------------------
do
  local s = st().rules
  -- Green ends at once; then it is Blue's turn.
  for _=1,6 do
    if call{op='public'}.turn.seat=='Blue' and not st().pending and #st().queue==0 then break end
    local p = st().pending
    if p then local v = view(p.seat); if p.seat=='Blue' then click('Blue', 'Blue|opt:1') else act(p.seat, v.legalActions[1], v) end
    elseif #st().queue>0 then drain()
    else green = view('Green'); act('Green', find(green.legalActions, function(a) return a.type=='end' end), green) end
  end
  eq(call{op='public'}.turn.seat, 'Blue')
  has(W.xml, 'Blue|done', 'Blue has a Done button')
  s = st().rules -- each Monster Phase leaves a new rules state
  local i = 3
  local hero = s.heroes[i]
  local from = hero.space
  -- An unfollowable move: the Scientist put further away than four actions can walk.
  local far, farthest = nil, 0
  local dist = Horrified.distances(s, from, false)
  for name,dd in pairs(dist) do if dd>farthest or (dd==farthest and far and name<far) then far, farthest = name, dd end end
  assert(farthest>s.actions, 'somewhere out of reach')
  do
    W.byGuid[P.heroes.scientist.figure].pos = HT.heroSpot(P, D, 'scientist', far)
    eq(control('done', {seat='Blue'}).result, 'rejected')
    assert(near(P.heroes.scientist.figure, HT.heroSpot(P, D, 'scientist', from)), 'put back')
    assert(said('couldn\'t follow'), 'and said why')
  end
  -- A real turn: one step to a place with items, and pick one up there.
  local next, tokenId = nil, nil
  local places = {} for name,dd in pairs(dist) do if dd==1 then places[#places+1] = name end end
  table.sort(places)
  for _,name in ipairs(places) do
    for k,t in ipairs(P.itemTokens) do if t.place==name and not tokenId then next, tokenId = name, k end end
  end
  assert(next, 'a place with items next door')
  -- Put that item on the board at that space for the test.
  for _,list in pairs(s.at) do for n=#list,1,-1 do if list[n]==tokenId then table.remove(list, n) end end end
  for n=#s.bag,1,-1 do if s.bag[n]==tokenId then table.remove(s.bag, n) end end
  s.at[next] = s.at[next] or {}; table.insert(s.at[next], tokenId)
  HT.sync(st(), Workshop.tts(), P, D, s)
  W.byGuid[P.heroes.scientist.figure].pos = HT.heroSpot(P, D, 'scientist', next)
  local badge = W.badges.Blue
  W.byGuid[P.itemTokens[tokenId].guid].pos = {x=badge[1]+3, y=1, z=badge[2]+1}
  local res = control('done', {seat='Blue'})
  eq(res.result, 'applied', 'done: '..tostring(res.reason))
  eq(s.heroes[i].space==next or st().rules.heroes[i].space==next, true, 'the Scientist moved')
  local holds = false for _,id in ipairs(st().rules.heroes[i].items) do if id==tokenId then holds = true end end
  assert(holds, 'and picked up the item')
  assert(said('Blue (person, the Scientist): Move to'), 'the inferred move announced')
  drain()
  eq(call{op='public'}.turn.seat, 'Red', 'back round to Red')
end
print('Horrified agent Done tests passed')

-- Learning an item's number ----------------------------------------------------------------------------------------
do
  local s = st().rules
  local unknownId
  for k,t in ipairs(P.itemTokens) do if not D.items[t.name] and not unknownId then unknownId = k end end
  local name = P.itemTokens[unknownId].name
  for _,list in pairs(s.at) do for n=#list,1,-1 do if list[n]==unknownId then table.remove(list, n) end end end
  for n=#s.bag,1,-1 do if s.bag[n]==unknownId then table.remove(s.bag, n) end end
  local place = P.itemTokens[unknownId].place
  s.at[place] = s.at[place] or {}; table.insert(s.at[place], unknownId)
  st().revision = st().revision+1
  pub = call{op='public'}
  local u = find(pub.state.unknownItems, function(x) return x.name==name end)
  assert(u, name..' is listed as unknown'); eq(u.colour, P.itemTokens[unknownId].colour)
  local asked = false for _,w in ipairs(pub.waitingFor) do if w.seat=='Blue' and w.kind=='learn' then asked = true end end
  assert(asked, 'the person at the table is asked')
  has(W.xml, 'Blue|learn:4')
  -- Answer every unknown item on view, the first being ours.
  local first = st().learned
  click('Blue', 'Blue|learn:4')
  local learned = call{op='public'}.state.learnedItems
  local got = nil for n,l in pairs(learned) do got = got or l end
  assert(got and got.strength==4 and string.find(got.how, 'Blue', 1, true), 'learned with how')
  eq(control('learn', {item='Nothing', strength=3}).result, 'rejected')
  eq(control('learn', {item=name, strength=5, how='read from the token image'}).result, 'applied')
  eq(st().rules.items[unknownId].strength, 5)
  eq(call{op='public'}.state.learnedItems[name].how, 'read from the token image')
end
print('Horrified agent learning tests passed')

-- Paired hidden state: the bag order and the deck orders never show in any view -------------------------------------
do
  local function strip(v) v.announcements = nil; return J.encode(v) end
  local base = st()
  local twin = (function(t) local function copy(x) if type(x)~='table' then return x end local o = {} for k,y in pairs(x) do o[k] = copy(y) end return o end return copy(t) end)(base)
  twin.rules.board = base.rules.board
  local function reverse(list) local o = {} for k=#list,1,-1 do o[#o+1] = list[k] end return o end
  twin.rules.bag = reverse(twin.rules.bag); twin.rules.monsterDeck = reverse(twin.rules.monsterDeck); twin.rules.perkDeck = reverse(twin.rules.perkDeck)
  assert(twin.rules.bag[1]~=base.rules.bag[1] and twin.rules.monsterDeck[1]~=base.rules.monsterDeck[1], 'the twin differs only in hidden order')
  local T = Workshop.tts()
  eq(strip(A.public(base, T, P)), strip(A.public(twin, T, P)), 'public views match')
  for _,colour in ipairs(base.order) do eq(strip(A.view(base, T, P, colour)), strip(A.view(twin, T, P, colour)), colour..' views match') end
  local text = strip(A.public(base, T, P))
  assert(not string.find(text, '"monsterDeck"', 1, true) and not string.find(text, '"bag"', 1, true), 'no deck or bag lists')
end
print('Horrified agent paired hidden-state tests passed')

-- takeover, release, pause -----------------------------------------------------------------------------------------
do
  eq(control('takeover', {seat='Blue'}).result, 'rejected', 'Blue is not a Buddy seat')
  eq(control('takeover', {seat='Green'}).result, 'applied')
  local g = find(call{op='public'}.seats, function(s) return s.colour=='Green' end); eq(g.controller, 'person')
  green = view('Green')
  if #green.legalActions>0 then eq(act('Green', green.legalActions[1], green).result, 'rejected', 'Buddy steps back from a taken-over seat') end
  eq(control('release', {seat='Green'}).result, 'applied')
  eq(control('pause').result, 'applied'); eq(call{op='public'}.status, 'paused'); eq(#call{op='public'}.waitingFor, 0)
  red = view('Red'); eq(#red.legalActions, 0, 'nothing to do while paused')
  eq(control('pause').result, 'rejected'); eq(control('resume').result, 'applied')
end
print('Horrified agent control tests passed')

-- Item numbers learned in an earlier game, given at start, are used instead of asking again -------------------------
do
  local W2 = fresh()
  seatsAre({Blue='person', Red='buddy'})
  local unknown = {}
  for k,t in ipairs(P.itemTokens) do if not D.items[t.name] and not unknown[t.name] then unknown[t.name] = k; unknown[#unknown+1] = t.name end end
  local rifleLike, other = unknown[1], unknown[2]
  local res = control('start', {seed=5, learned={
    [rifleLike]={strength=6, colour=P.itemTokens[unknown[rifleLike]].colour, how='told by Blue at the table, 11 November'},
    [other]={strength=2},
    Nonsense={strength=3}, Torch={strength=1}, [unknown[3]]={strength=12}}})
  eq(res.result, 'applied', 'start with learned numbers: '..tostring(res.reason))
  has(res.reason, 'Nonsense'); has(res.reason, unknown[3])
  local s = st().rules
  for id,it in pairs(s.items) do
    if it.name==rifleLike then eq(it.strength, 6, rifleLike..' strength from memory') end
    if it.name==other then eq(it.strength, 2) end
    if it.name=='Torch' then eq(it.strength, 5, 'the rulebook number wins over memory') end
    if it.name==unknown[3] then eq(it.strength, nil, 'an impossible number is ignored') end
  end
  -- Put one on the board: nobody is asked about it.
  local id = unknown[rifleLike]
  for _,list in pairs(s.at) do for n=#list,1,-1 do if list[n]==id then table.remove(list, n) end end end
  for n=#s.bag,1,-1 do if s.bag[n]==id then table.remove(s.bag, n) end end
  local place = P.itemTokens[id].place
  s.at[place] = s.at[place] or {}; table.insert(s.at[place], id)
  st().revision = st().revision+1
  pub = call{op='public'}
  for _,u in ipairs(pub.state.unknownItems) do assert(u.name~=rifleLike, rifleLike..' is not asked about again') end
  eq(pub.state.learnedItems[rifleLike].strength, 6); eq(pub.state.learnedItems[rifleLike].how, 'told by Blue at the table, 11 November')
  eq(pub.state.learnedItems[other].how, 'remembered from an earlier game')
  eq(pub.state.learnedItems.Torch, nil)
  local onBoard = find(pub.state.items[place], function(x) return x.id==id end)
  eq(onBoard.strength, 6, 'the view shows the number')
  -- A colour that doesn't match the token is a different item: ignored.
  fresh(); seatsAre({Red='buddy'})
  local bad = control('start', {learned='nonsense'})
  eq(bad.result, 'rejected', 'learned must be a table'); has(bad.reason, 'learned'); eq(st().phase, 'seating')
  local wrongColour = P.itemTokens[unknown[rifleLike]].colour=='red' and 'blue' or 'red'
  res = control('start', {learned={[rifleLike]={strength=4, colour=wrongColour}}})
  eq(res.result, 'applied'); has(res.reason, rifleLike)
  for _,it in pairs(st().rules.items) do if it.name==rifleLike then eq(it.strength, nil) end end
  eq(next(st().learned), nil, 'nothing kept from an ignored entry')
end
print('Horrified agent remembered-number tests passed')

-- The map in the public view, and explicit destinations on actions ---------------------------------------------------
do
  fresh()
  local seating = call{op='public'}
  eq(seating.map.spaces.Lagoon, 'water', 'the map is there before the game too')
  seatsAre({Blue='person', Red='buddy', Green='buddy'})
  eq(control('start', {seed=3, monsters={'dracula','creature','frankenstein'}}).result, 'applied')
  pub = call{op='public'}
  local map = pub.map
  local n = 0 for _ in pairs(map.spaces) do n = n+1 end
  eq(n, 26); eq(map.spaces.Lagoon, 'water'); eq(map.spaces['West Bridge'], 'bridge'); eq(map.spaces['North Junction'], 'street'); eq(map.spaces.Barn, 'place')
  eq(#map.paths, #D.board.paths); eq(#map.waterPaths, #D.board.waterPaths)
  eq(#map.paths[1], 2, 'a path is a pair of spaces')
  eq(#map.bridges, 2); assert(map.bridges[1]=='East Bridge' and map.bridges[2]=='West Bridge')
  eq(map.homes.Renfield, 'Hospital'); eq(map.homes['Wilbur & Chick'], 'Dungeon')
  eq(#map.tasks.dracula.coffins, 4); eq(map.tasks.dracula.start, 'Crypt')
  eq(map.tasks.creature.advance, 'Camp'); eq(#map.tasks.creature.boatPath, 20)
  eq(map.tasks.frankenstein.target, 11); eq(map.tasks.bride.target, 8); eq(map.tasks.frankenstein.advance, 'his space')
  eq(map.tasks.mummy, nil, 'only the Monsters in this game')
  eq(map.heroes.mayor.start, 'Theatre'); eq(map.heroes.mayor.actions, 5)
  assert(#J.encode(pub)<48000, 'the public view stays under 48 KB ('..#J.encode(pub)..')')
  -- Red holds one of every kind of Perk that moves something; Green and Blue stand with the Mayor.
  local s = st().rules
  s.heroes[1].perks = {10903, 10904, 10905, 10907, 10909, 10910, 10911, 10918, 10917, 10915, 10916, 10902}
  s.heroes[2].space = 'Theatre'; s.heroes[3].space = 'Theatre'
  local id = nil for k,t in ipairs(P.itemTokens) do if t.name=='Torch' then id = k end end
  table.insert(s.heroes[2].items, id); table.insert(s.heroes[1].items, id+1)
  st().revision = st().revision+1
  local raw = TTSBuddy.handle(J.encode({protocol=2, op='view', seat='Red', callId='big'}))
  assert(#raw<48000, 'Red\'s view with every Perk stays under 48 KB ('..#raw..')')
  red = J.decode(raw)
  assert(red.trimmed>0, 'so many Perks need trimming')
  assert(find(red.legalActions, function(a) return a.type=='end' end), 'trimming never touches the turn\'s own actions')
  assert(find(red.legalActions, function(a) return a.type=='share' end), 'nor the turn\'s sharing')
  -- One Perk at a time, the fields each kind carries.
  local function holding(cards) s.heroes[1].perks = cards; st().revision = st().revision+1; return view('Red') end
  red = holding({10903, 10905, 10910})
  eq(red.trimmed, 0, 'three Perks fit untrimmed')
  local taxi = find(red.legalActions, function(a) return a.perk=='taxi' and a.heroSeat=='Green' and a.to=='Barn' end)
  assert(taxi, 'a taxi for Green to the Barn, with its destination and seat')
  eq(taxi.label, 'Taxi the Explorer to the Barn'); eq(taxi.hero, 2); eq(taxi.needsConsentFrom, 'Green')
  local rush = find(red.legalActions, function(a) return a.perk=='rush' and a.heroSeat=='Red' end)
  assert(rush and type(rush.to)=='string' and #rush.path>=1 and rush.path[#rush.path]==rush.to, 'rush has to and path')
  local hurry = find(red.legalActions, function(a) return a.perk=='hurry' end)
  assert(hurry and hurry.heroSeat=='Red' and hurry.to==hurry.path[#hurry.path], 'hurry has to and path')
  red = holding({10904, 10907, 10918}); eq(red.trimmed, 0)
  local place = find(red.legalActions, function(a) return a.perk=='place-dracula' and a.place=='Barn' end)
  assert(place and place.monster=='dracula' and place.to=='Barn', 'putting Dracula names him and the place')
  local push = find(red.legalActions, function(a) return a.perk=='place-dracula' and a.place==nil and a.monster=='creature' end)
  assert(push and push.to==push.path[#push.path], 'moving any Monster names it, the route and the end')
  local bride = find(red.legalActions, function(a) return a.perk=='place-frankenstein' and a.monster=='bride' end)
  assert(bride and bride.place and bride.to==bride.place, 'Frankenstein\'s card can put the Bride')
  local repel = find(red.legalActions, function(a) return a.perk=='repel' end)
  assert(repel and repel.monster and repel.to==repel.path[#repel.path], 'repel names the Monster and where it goes')
  s.heroes[3].space = 'Inn' -- someone elsewhere to gather
  red = holding({10911, 10909}); eq(red.trimmed, 0)
  local gather = find(red.legalActions, function(a) return a.perk=='gather' and #a.heroSeats>1 end)
  assert(gather and gather.to and gather.heroSeats[1], 'gather names the space and the seats moved')
  local deliver = find(red.legalActions, function(a) return a.perk=='delivery' and a.fromSeat=='Red' end)
  assert(deliver and deliver.toSeat and #deliver.items>=1, 'delivery names both seats and the Items')
  local take = find(red.legalActions, function(a) return a.type=='share' and a.fromSeat=='Green' end)
  assert(take and take.toSeat=='Red' and take.needsConsentFrom=='Green', 'sharing names both seats')
  local walk = find(red.legalActions, function(a) return a.type=='move' end)
  assert(walk and walk.to and walk.label=='Move to the '..walk.to, 'moves keep their labels and destinations')
end
print('Horrified agent map and destination tests passed')

-- The tutorial on the table: the seat panel's Tutorial button, lessons, practice, teach and Leave tutorial ----------
do
  fresh()
  seatsAre({Blue='person', Red='buddy'})
  has(W.xml, 'id="tutorial"', 'the seat panel has a Tutorial button')
  click('Red', 'tutorial'); eq(st().tutorial, nil, 'only the host opens the tutorial')
  click('Blue', 'tutorial')
  pub = call{op='public'}
  eq(pub.status, 'tutorial'); eq(pub.phase, 'seating'); eq(#pub.waitingFor, 0)
  eq(pub.tutorial.game, 'horrified'); eq(pub.tutorial.step, 1); eq(pub.tutorial.total, 12); eq(pub.tutorial.stepId, 'drafted')
  assert(string.find(pub.tutorial.text, 'drafted', 1, true), 'the first step says the rules are drafted')
  has(W.xml, 'Tutorial 1 of 12', 'the panel shows the step'); has(W.xml, 'id="tnext"'); has(W.xml, 'id="tleave"')
  eq(control('start').result, 'rejected', 'no game while the tutorial is open')
  -- teach: one line for the step on screen only, escaped on the panel.
  eq(call{op='teach', stepId='goal', text='Too early'}.result, 'rejected')
  eq(call{op='teach', stepId='drafted', text=42}.result, 'rejected')
  local taught = call{op='teach', stepId='drafted', text='<b>Learn</b> & "play"'}
  eq(taught.result, 'applied'); eq(call{op='public'}.tutorial.note, '<b>Learn</b> & "play"')
  has(W.xml, 'Buddy: &lt;b&gt;Learn&lt;/b&gt; &amp; &quot;play&quot;'); assert(not string.find(W.xml, '<b>', 1, true), 'notes are escaped')
  click('Red', 'tnext'); eq(call{op='public'}.tutorial.step, 1, 'only the host moves the tutorial on')
  click('Blue', 'tnext'); click('Blue', 'tnext'); click('Blue', 'tnext')
  pub = call{op='public'}
  eq(pub.tutorial.stepId, 'villagers'); eq(pub.tutorial.needsPractice, true); assert(#pub.tutorial.choices>=2, 'the practice choices are in the view')
  eq(pub.tutorial.note, nil, 'a new step clears the old note')
  click('Blue', 'tnext'); eq(call{op='public'}.tutorial.stepId, 'villagers', 'practise before moving on')
  has(W.xml, 'id="tpick:1"', 'practice moves are panel buttons')
  local home
  for _,c in ipairs(pub.tutorial.choices) do if c.label=='Guide Renfield to the Hospital' then home = c.option end end
  assert(home, 'guiding Renfield home is offered')
  click('Blue', 'tpick:'..home)
  pub = call{op='public'}; eq(pub.tutorial.practiceDone, true); assert(string.find(pub.tutorial.feedback, 'Renfield', 1, true))
  -- The Buddy window can do the same through control.
  eq(control('next').result, 'applied'); eq(call{op='public'}.tutorial.stepId, 'items')
  eq(control('next').result, 'applied')
  local dr = call{op='public'}.tutorial
  local smash for _,c in ipairs(dr.choices) do if string.find(c.label, 'Smash', 1, true) then smash = c.option end end
  eq(control('practice', {option=smash}).result, 'applied'); eq(call{op='public'}.tutorial.practiceDone, true)
  eq(control('practice', {option=1}).result, 'rejected', 'nothing more to practise on that step')
  -- Buddy can't act during the tutorial.
  eq(call{op='act', requestId='tut-act', seat='Red', matchId='', revision=st().revision, actionId='1:1'}.result, 'rejected')
  click('Blue', 'tleave')
  pub = call{op='public'}
  eq(pub.status, 'running'); eq(pub.tutorial, nil); eq(pub.phase, 'seating')
  has(W.xml, 'id="start"', 'back to the seat panel')
  eq(control('leave').result, 'rejected', 'no tutorial to leave')
  eq(control('tutorial').result, 'applied'); eq(call{op='public'}.tutorial.step, 1, 'a fresh tutorial starts at the beginning')
  eq(control('leave').result, 'applied')
  eq(control('start', {seed=4}).result, 'applied')
  eq(control('tutorial').result, 'rejected', 'the tutorial is for before the game')
end
print('Horrified agent tutorial tests passed')

-- The guided first game: summaries before each Hero Phase, previews before Monster steps, and Buddy's moves confirmed
local function guideOf() return call{op='public'}.guide end
do
  fresh()
  seatsAre({Blue='person', Red='buddy', Green='buddy'})
  eq(control('start', {seed=21, monsters={'dracula','creature'}, guided=true}).result, 'applied')
  pub = call{op='public'}
  eq(pub.guided.confirm, true, 'Buddy shows its moves first while the rules are drafted')
  local g = pub.guide
  assert(g, 'a summary before the first Hero Phase'); eq(g.kind, 'hero'); eq(g.seat, 'Red')
  assert(string.find(g.text, 'Mayor', 1, true) and string.find(g.text, '5 actions', 1, true), 'the summary names the Hero and actions: '..g.text)
  assert(#g.text<=400)
  eq(#pub.waitingFor, 1); eq(pub.waitingFor[1].seat, 'Red'); eq(pub.waitingFor[1].kind, 'guide')
  red = view('Red'); eq(#red.legalActions, 1); eq(red.legalActions[1].type, 'next')
  has(W.xml, g.text, 'the person sees the summary on their panel')
  -- teach: Buddy's one line for the guide on screen.
  eq(call{op='teach', stepId='wrong', text='No'}.result, 'rejected')
  eq(call{op='teach', stepId=g.id, text='Head for the Torch at the Barn.'}.result, 'applied')
  eq(guideOf().note, 'Head for the Torch at the Barn.'); has(W.xml, 'Buddy: Head for the Torch at the Barn.')
  eq(control('next', {seat='Red'}).result, 'rejected', 'a Buddy seat moves on itself')
  eq(act('Red', red.legalActions[1], red).result, 'applied')
  eq(guideOf(), nil)
  -- A Buddy move waits for the person's OK.
  red = view('Red')
  local move = find(red.legalActions, function(a) return a.type=='move' end)
  local res = act('Red', move, red)
  eq(res.result, 'waiting'); has(res.reason, 'Blue')
  eq(st().rules.heroes[1].space, 'Theatre', 'nothing moved yet')
  local w = call{op='public'}.waitingFor; eq(#w, 1); eq(w[1].seat, 'Blue'); eq(w[1].kind, 'confirm')
  local blue = view('Blue'); eq(blue.decision.kind, 'confirm'); has(blue.decision.prompt, move.label)
  has(W.xml, 'Blue|yes'); has(W.xml, 'Blue|no')
  eq(control('yes', {seat='Red'}).result, 'rejected', 'Buddy cannot OK its own move')
  eq(control('yes', {seat='Blue'}).result, 'applied')
  eq(st().rules.heroes[1].space, move.to, 'the move happened once the person agreed')
  red = view('Red'); move = find(red.legalActions, function(a) return a.type=='move' end)
  eq(act('Red', move, red).result, 'waiting')
  local where = st().rules.heroes[1].space
  click('Blue', 'Blue|no')
  eq(st().rules.heroes[1].space, where, 'a no leaves it undone'); eq(st().pending, nil); assert(said('chooses again'))
  -- The person can stop the confirmations.
  eq(control('confirm', {on=false}).result, 'applied'); eq(call{op='public'}.guided.confirm, false)
  red = view('Red'); move = find(red.legalActions, function(a) return a.type=='move' end)
  eq(act('Red', move, red).result, 'applied', 'no OK needed any more')
  -- Ending the turn: each Monster Phase step is previewed and waits for Next.
  red = view('Red')
  eq(act('Red', find(red.legalActions, function(a) return a.type=='end' end), red).result, 'applied')
  for _=1,6 do
    local p = st().pending
    if not p then break end
    local v = view(p.seat)
    if p.seat=='Blue' then control('answer', {seat='Blue', option=1}) else act(p.seat, v.legalActions[1], v) end
  end
  local previews, guard = 0, 0
  while guard<60 do
    guard = guard+1
    W.advance(3); TTSBuddy.tick()
    g = guideOf()
    if g and g.kind=='hero' then break end
    if g then
      eq(g.kind, 'monster'); eq(g.seat, 'Red', 'Red\'s Monster Phase'); assert(string.find(g.text, '^Next: '), 'a preview: '..g.text)
      eq(call{op='public'}.busy, true)
      local before = #st().queue
      W.advance(5); TTSBuddy.tick(); eq(#st().queue, before, 'the queue waits for Next')
      previews = previews+1
      red = view('Red'); eq(red.legalActions[1].type, 'next')
      eq(act('Red', red.legalActions[1], red).result, 'applied')
    end
  end
  assert(previews>=2, 'at least the draw and a strike are previewed ('..previews..')')
  g = guideOf(); eq(g.kind, 'hero'); eq(g.seat, 'Green', 'then Green\'s summary')
  eq(call{op='public'}.busy, false)
end
print('Horrified agent guided game tests passed')

-- A whole guided game with a person seat: every pause and confirmation is answered, and the game ends --------------
do
  fresh()
  seatsAre({Blue='person', Red='buddy', Green='buddy'})
  eq(control('start', {seed=31, monsters={'dracula','creature'}, guided=true}).result, 'applied')
  math.randomseed(31)
  local kinds, steps = {}, 0
  while st().phase=='playing' and steps<6000 do
    steps = steps+1
    W.advance(3); TTSBuddy.tick()
    if st().phase~='playing' then break end
    pub = call{op='public'}
    local w = pub.waitingFor[1]
    if w then
      kinds[w.kind] = (kinds[w.kind] or 0)+1
      local person = find(pub.seats, function(s) return s.colour==w.seat end).controller=='person'
      if w.kind=='learn' then control('learn', {item=pub.state.unknownItems[1].name, strength=3})
      elseif person then
        if w.kind=='guide' then eq(control('next', {seat=w.seat}).result, 'applied')
        elseif w.kind=='turn' then eq(control('done', {seat=w.seat}).result, 'applied')
        elseif w.kind=='confirm' or w.kind=='consent' then control('yes', {seat=w.seat})
        elseif w.kind=='decision' then control('answer', {seat=w.seat, option=1}) end
      else
        local v = view(w.seat)
        assert(#v.legalActions>0, w.seat..' waited for with nothing to do ('..w.kind..')')
        local choice
        if w.kind=='turn' then
          local useful = {}
          for _,a in ipairs(v.legalActions) do if a.type=='move' or a.type=='pickup' or a.type=='advance' or a.type=='defeat' then useful[#useful+1] = a end end
          if st().rules.actions>0 and #useful>0 and math.random(4)>1 then choice = useful[math.random(#useful)]
          else choice = find(v.legalActions, function(a) return a.type=='end' end) end
        elseif w.kind=='perk' then choice = find(v.legalActions, function(a) return a.type=='pass' end)
        else choice = v.legalActions[1] end
        local r = act(w.seat, choice, v)
        assert(r.result~='rejected', w.seat..' '..choice.type..' rejected: '..tostring(r.reason))
      end
    end
  end
  eq(st().phase, 'finished', 'the guided game finished')
  for _,k in ipairs({'guide', 'confirm', 'turn'}) do assert((kinds[k] or 0)>0, 'the guided game waited for '..k) end
end
print('Horrified agent whole guided game passed')

-- A whole game through the agent: Red and Green are Buddies, Blue a person ------------------------------------------
do
  local games = {won=0, lost=0}
  for seed=1,3 do
    fresh()
    seatsAre({Blue='person', Red='buddy', Green='buddy'})
    eq(control('start', {seed=100+seed, monsters={'dracula','creature'}}).result, 'applied')
    local steps = 0
    math.randomseed(seed)
    while st().phase=='playing' and steps<3000 do
      steps = steps+1
      if #st().queue>0 then drain() end
      if st().phase~='playing' then break end
      pub = call{op='public'}
      local w = pub.waitingFor[1]
      assert(w, 'someone is always waited for while playing (step '..steps..')')
      if w.kind=='learn' then
        local u = st().rules and pub.state.unknownItems[1]
        control('learn', {item=u.name, strength=3})
      elseif pub.seats and find(pub.seats, function(s) return s.colour==w.seat end).controller=='person' then
        if w.kind=='turn' then
          local res = control('done', {seat=w.seat}); eq(res.result, 'applied', 'done: '..tostring(res.reason))
        elseif w.kind=='consent' then control('yes', {seat=w.seat})
        elseif w.kind=='decision' then control('answer', {seat=w.seat, option=1}) end
      else
        local v = view(w.seat)
        assert(#v.legalActions>0, w.seat..' waited for with nothing to do ('..w.kind..')')
        local choice
        if w.kind=='turn' then
          local useful = {}
          for _,a in ipairs(v.legalActions) do if a.type~='perk' and a.type~='end' and a.type~='special' then useful[#useful+1] = a end end
          if st().rules.actions>0 and #useful>0 and math.random(4)>1 then choice = useful[math.random(#useful)]
          else choice = find(v.legalActions, function(a) return a.type=='end' end) end
        elseif w.kind=='perk' then choice = find(v.legalActions, function(a) return a.type=='pass' end)
        else choice = v.legalActions[1] end
        local res = act(w.seat, choice, v)
        assert(res.result~='rejected', w.seat..' '..choice.type..' rejected: '..tostring(res.reason))
      end
      -- The table keeps up with the rules once nothing is moving.
      if #st().queue==0 and st().rules then
        for i,h in ipairs(st().rules.heroes) do if h.space then assert(near(P.heroes[h.id].figure, HT.heroSpot(P, D, h.id, h.space)), h.id..' figure in step') end end
        for name,m in pairs(st().rules.monsters) do if m.space then assert(near(P.monsters[name].figure, HT.monsterSpot(P, D, name, m.space)), name..' figure in step') end end
      end
    end
    eq(st().phase, 'finished', 'game '..seed..' finished within the step limit')
    games[st().result] = games[st().result]+1
    pub = call{op='public'}
    assert(pub.result=='won' or pub.result=='lost'); assert(pub.winner=='heroes' or pub.winner=='monsters')
  end
  print('Horrified whole games: '..games.won..' won, '..games.lost..' lost; largest response '..biggest..' bytes')
  assert(biggest<48000, 'every response stays under 48 KB')
end
print('Horrified agent tests passed')

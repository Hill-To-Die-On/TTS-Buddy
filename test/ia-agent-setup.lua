-- The Imperial Assault table agent and the mod's own campaign setup (tts/imperial-assault/agent/setup.lua and
-- setup-flow.lua), on the fake table with the mod's menu, organisers and laid-out cards (test/fake-imperial-assault.lua,
-- opts.modSetup). Run by src/run-lua.js with the agent bundle.
local bundle = arg and arg[1]
assert(bundle, 'pass the Imperial Assault agent bundle (src/run-lua.js does)')
dofile('test/fake-tts.lua')
dofile(bundle)
dofile('test/fake-imperial-assault.lua')
local J, A, U = Workshop.json, IAAgent, IASetup
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function has(text, part, label) assert(type(text)=='string' and string.find(text, part, 1, true), (label or 'text')..' should contain '..part..': '..tostring(text)) end
local function hasnt(text, part, label) assert(not string.find(text, part, 1, true), (label or 'text')..' should not contain '..part) end
local function find(list, pred) for _,a in ipairs(list or {}) do if pred(a) then return a end end end

local W
local calls = 0
local function fresh(opts)
  W = FakeTTS.imperialAssault(IAProfile, opts)
  W.installIA()
  TTSBuddy.imperialAssault = A.newState()
  return W
end
local function call(req)
  calls = calls+1
  req.protocol = req.protocol or 2
  req.callId = req.callId or calls
  local raw = TTSBuddy.handle(J.encode(req))
  local res = J.decode(raw)
  W.frame()
  return res, raw
end
local function st() return TTSBuddy.imperialAssault end
local function control(command, extra)
  local req = {op='control', requestId='c'..calls..'-'..command, command=command}
  for k,v in pairs(extra or {}) do req[k] = v end
  return call(req)
end
local function view(seat) return call{op='view', seat=seat} end
local function act(seat, id, v)
  v = v or view(seat)
  return call{op='act', requestId='a'..calls, seat=seat, matchId=v.matchId, revision=v.revision, actionId=id or v.suggested}
end
local function chat() local t = {} for i,s in ipairs(W.said) do t[i] = s.text end return table.concat(t, '\n') end
local function said(part) return string.find(chat(), part, 1, true)~=nil end
local function onMat(obj, colour) local m = U.MATS[colour]; return math.abs(obj.pos.x-m.x)<=U.MAT_HALF.x and math.abs(obj.pos.z-m.z)<=U.MAT_HALF.z end
local function onImperial(obj) return U.onImperial(obj.pos) end
local function described(d) for _,o in ipairs(W.objects) do if o.description==d then return o end end end

-- Before the expansions are chosen: Buddy waits, advises, draws nothing -------------------------------------------------
fresh({modSetup='menu'})
local hello = call{op='hello'}
eq(hello.table.matched, true, 'the Imperial playmat, not the Core Set bag the mod destroys, identifies the table')
local pub = call{op='public'}
eq(pub.phase, 'setup'); has(pub.note, 'Choose the expansions')
assert(said('untick all eight expansions'), 'it recommends the expansions for a Core campaign: '..chat())
-- The whole list of what is ticked, on a line short enough for the Buddy window (Node keeps 400 characters a line).
has(chat(), 'Ticked now: The Bespin Gambit, Return to Hoth, Jabbas Realm, Twin Shadows, Ally and Villain Packs, Heart of the Empire, Tyrants of Lothal and IACP.', 'and says all that is ticked')
for _,s in ipairs(W.said) do assert(#s.text<=400, 'a line the Buddy window would cut: '..s.text) end
local refused = control('start')
eq(refused.result, 'rejected'); has(refused.reason, 'setup isn\'t finished')
eq(#pub.waitingFor, 0, 'nobody is waited for: the mod\'s menu is the people\'s')
eq(W.byGuid[U.MENU].pos.x, -2.2, 'the expansion menu stays where it is: nothing is laid out under it yet')
-- Nobody has said who plays, so Buddy only offers to set up a Core campaign: on its board, in the chat and the window.
assert(said('type setup core in the Buddy window'), chat())
eq(#W.menuCalls, 0, 'nothing pressed on the mod\'s menu unasked')
local function boardButton(part)
  for i,id in ipairs(st().buttons or {}) do
    local b = W.byGuid[st().board].buttonList[i]
    if b and string.find(b.label, part, 1, true) then return i, id end
  end
end
assert(st().board and boardButton('Set up a Core campaign'), 'the offer is a button on Buddy\'s board')
print('Imperial Assault setup menu tests passed')

-- A person presses the board's button: Buddy unticks only what is ticked, through the menu's own functions, then its Done.
fresh({modSetup='menu', unticked={'IACP'}})
call{op='seats', assign={Blue='person', Red='buddy'}}
call{op='public'}
eq(#W.menuCalls, 0, 'with a person at the table, Buddy asks first')
local n = boardButton('Set up a Core campaign')
local boardGuid = st().board
A.press(st(), Workshop.tts(), 'Blue', n)
local pressed = table.concat(W.menuCalls, ',')
eq(pressed, 'Menu1Press,Menu2Press,Menu3Press,Menu4Press,Menu5Press,Menu6Press,Menu7Press,Done', 'the seven ticked sets, then Done')
has(W.byGuid[U.MENU].buttons[1].label or '', 'Friendly Help Menu', 'the mod\'s Done ran')
eq(W.byGuid[boardGuid], nil, 'Buddy\'s board is out of the way before the mod lays its cards out')
assert(said('Buddy unticked all eight expansions on the mod\'s menu and pressed its Done'), chat())
call{op='public'}
eq(st().setupSnap.phase, 'choosing', 'the mod\'s help menu is next')
local again = control('setupCore')
eq(again.result, 'applied', 'nothing left to do once the expansions are chosen'); eq(W.menuDone, 1, 'and Done is not pressed again')
print('Imperial Assault setup core tests passed')

-- The Buddy window's setup core does the same.
fresh({modSetup='menu'})
call{op='seats', assign={Blue='person'}}
call{op='public'}
eq(control('setupCore').result, 'applied')
eq(W.menuDone, 1, 'Done pressed once')
eq(#W.menuCalls, 9, 'all eight ticks, then Done')

-- An all-Buddy table: nobody to ask, so Buddy sets up a Core campaign itself, once, and says so.
fresh({modSetup='menu'})
call{op='seats', assign={Blue='buddy', Red='buddy'}}
call{op='public'}
call{op='public'}
eq(W.menuDone, 1, 'Buddy pressed Done itself, once')
assert(said('Nobody at this table is a person, so Buddy sets up a Core campaign itself'), chat())
-- With nobody to tell, the setup's note is empty (the table's chat says each step), and no Buddy seat is told to drag.
local allBuddyPub = call{op='public'}
eq(allBuddyPub.note, '', 'no note for steps only Buddy takes')
assert(not said('drag your hero sheet'), 'Buddy seats are not told to drag their sheets: '..chat())
-- A setup core typed after Buddy did it is no trouble.
eq(control('setupCore').result, 'applied', 'nothing left to do, and nothing turned down')
print('Imperial Assault setup all-Buddy menu tests passed')

-- The cards laid out: heroes on the organisers, the Empire's class and agenda, the greens, the side deck -----------------
fresh({modSetup='choosing'})
local greys0 = #W.sideDeck.grey.cards
call{op='seats', assign={Blue='person', Red='buddy'}}
eq(control('options', {heroes={Blue='fenn', Red='gaarkhan'}, campaign={group='friday'}, seed=5}).result, 'applied')
pub = call{op='public'}
eq(pub.phase, 'setup')
assert(said('Step 2'), 'it guides the hero step')
-- The mod's help menu lies over the laid-out hero sheets: Buddy moves it, position only, once, and says so.
local menu = W.byGuid[U.MENU]
assert(math.abs(menu.pos.x-U.MENU_SPOT.x)<0.1 and math.abs(menu.pos.z-U.MENU_SPOT.z)<0.1, 'the help menu is moved off the card rows: '..menu.pos.x..','..menu.pos.z)
eq(#menu.buttons, 13, 'its buttons untouched')
assert(said('moved the mod\'s help menu'), chat())
menu.pos = {x=-2.2, y=2.2, z=2.5}
call{op='public'}
eq(menu.pos.x, -2.2, 'moved once only: someone may want it back')
-- Red (a Rebel Buddy) takes its own hero, the one it was started with, through the mod's components.
eq(pub.waitingFor[1].seat, 'Red'); eq(pub.waitingFor[1].kind, 'decision')
local red = view('Red')
eq(red.legalActions[1].kind, 'hero'); has(red.legalActions[1].label, 'Gaarkhan')
eq(act('Red').result, 'applied')
assert(onMat(W.heroSheet['Gaarkhan'], 'Red'), 'Gaarkhan\'s sheet is on the Red organiser')
assert(said('Red (Buddy, Gaarkhan) takes Gaarkhan: its hero sheet goes onto the Red organiser.'), chat())
assert(not said('class deck go'), 'no word of Buddy moving a class deck: the mod does that')
-- The sheet slides there smoothly: a look at the table while it is still on its way doesn't offer the take again (the
-- overnight run said "takes Fenn Signis" twice).
do
  local sheet = W.heroSheet['Gaarkhan']
  local there = {x=sheet.pos.x, y=sheet.pos.y, z=sheet.pos.z}
  sheet.pos = {x=17.5, y=0.3, z=10}
  st().setupCache.force = true
  local again = view('Red')
  for _,a in ipairs(again.legalActions) do assert(a.kind~='hero', 'the take is not offered again: '..a.label) end
  sheet.pos = there
  local takes = 0 for _,s in ipairs(W.said) do if string.find(s.text, 'takes Gaarkhan', 1, true) then takes = takes+1 end end
  eq(takes, 1, 'said once')
end
-- By the organiser's own slots: the sheet on the hero sheet slot, unturned (the snap's rotation plus the mat's, not the
-- mod's laid-out 180).
local mat = W.byGuid[U.MATS.Red.guid]
local function slotAt(m, lx, lz) return m.positionToWorld({x=lx, y=0.15, z=lz}) end
local function near(obj, p) return math.abs(obj.pos.x-p.x)<0.05 and math.abs(obj.pos.z-p.z)<0.05 end
local function upright(obj) local y = obj.rot.y%360; return y<1 or y>359 end
local sheet = W.heroSheet['Gaarkhan']
assert(near(sheet, slotAt(mat, -0.025, -1.062)), 'on the hero sheet slot: '..sheet.pos.x..','..sheet.pos.z)
assert(upright(sheet), 'not turned: '..sheet.rot.y)
-- Buddy doesn't take the class deck or tokens itself: it presses the sheet's own button, the mod's Spawn, as the seat's
-- colour, once the sheet sits in its slot; the mod then brings the class deck out of its bag and the figure.
eq(#W.spawns, 0, 'not before the sheet has settled in its slot')
eq(#W.byGuid[U.CLASS_BAG].contents, 6, 'Buddy took no class deck out itself')
call{op='public'}
eq(#W.spawns, 1, 'Buddy pressed Gaarkhan\'s button'); eq(W.spawns[1].colour, 'Red'); eq(W.spawns[1].reloaded, false)
assert(said('Red (Buddy) pressed Gaarkhan\'s button: the mod set out Gaarkhan.'), chat())
assert(not said('Red: press the button'), 'Buddy never asks its own seat to press its button')
hasnt(call{op='public'}.note, 'Red: press', 'nor in the note')
assert(math.abs(W.spawns[1].rotY%360)<1, 'with the sheet unturned, so the mod\'s buttons and tokens come out the right way up')
local classDeck = W.byGuid['cd-gaarkhan']
assert(classDeck, 'the mod brought the class deck out')
call{op='public'}
eq(#W.spawns, 1, 'pressed once only')
local function st2() return TTSBuddy.imperialAssault end
pub = call{op='public'}
has(pub.note, 'Blue: drag your hero sheet')
W.drag('Jyn Odan', 'Blue')
pub = call{op='public'}
assert(said('The Blue organiser has Jyn Odan, not Fenn Signis'), chat())
eq(st2().seats[2].hero, 'jyn')
local blueMat = W.byGuid[U.MATS.Blue.guid]
assert(near(W.heroSheet['Jyn Odan'], slotAt(blueMat, -0.025, -1.062)) and upright(W.heroSheet['Jyn Odan']),
  'a person\'s sheet anywhere on their organiser counts, and Buddy snaps it into the slot')
pub = call{op='public'}
assert(said('Blue: press the button with Jyn Odan\'s name on your hero sheet'), chat())
eq(#W.spawns, 1, 'Buddy never presses a person\'s button')
has(pub.note, 'press the button', 'the heroes step waits for it')
W.press('Jyn Odan', 'Blue')
pub = call{op='public'}
-- The Empire's class: a lettered question for Black, the rules-based answer Military Might; it is open information.
eq(pub.waitingFor[1].seat, 'Black')
local black = view('Black')
eq(black.question.kind, 'setup'); eq(#black.question.options, 3); eq(black.question.answer, 'A')
has(black.question.options[1].text, 'Military Might')
eq(act('Black', nil, black).result, 'applied')
assert(onImperial(W.classDeck.mm), 'the Military Might deck is on the Imperial playmat')
assert(said('The Empire takes the Imperial class Military Might.'))
-- The agenda deck: six Core sets in the time period, face down as one deck in the games master's fog of war; which sets is never said.
black = view('Black')
eq(black.legalActions[1].kind, 'agenda')
eq(act('Black', nil, black).result, 'applied')
local agenda = described('Buddy: agenda deck')
local fog = W.byGuid[IAProfile.gmArea.fog]
assert(agenda and fog and agenda.is_face_down, 'one face-down agenda deck')
assert(math.abs(agenda.pos.x-fog.pos.x)<0.01 and math.abs(agenda.pos.z-fog.pos.z)<0.01, 'the agenda deck is in the games master\x27s fog of war, not on the open playmat')
eq(#agenda.cards, 18, 'six sets of three')
for name in pairs(W.agendaDeck) do hasnt(chat(), name, 'chat') end
assert(W.agendaDeck['Lord Vader\'s Command'].pos.z==-22, 'a set Buddy does not know stays where it was')
-- The greens: Red proposes four (each a different ally), and Blue says yes.
pub = call{op='public'}
eq(pub.waitingFor[1].seat, 'Red')
red = view('Red')
eq(red.legalActions[1].kind, 'greens'); eq(red.legalActions[1].needsConsentFrom, 'Blue')
eq(act('Red', nil, red).result, 'waiting')
pub = call{op='public'}
eq(pub.waitingFor[1].seat, 'Blue'); eq(pub.waitingFor[1].kind, 'consent')
eq(control('yes', {seat='Blue'}).result, 'applied')
assert(said('The green side missions are'), chat())
-- The side mission deck, from the campaign record: the red mission of each hero, the four greens, four grey unseen.
local side = described('Buddy: side mission deck')
assert(side and side.is_face_down, 'a face-down side mission deck: '..chat())
eq(#side.cards, 2+4+4)
eq(#W.sideDeck.grey.cards, greys0-4, 'the grey deck lost its four')
local cs = st().setup.campaign
assert(cs and cs.record.imperial.class=='militaryMight', 'the record has the class chosen on the table')
eq(cs.record.heroes[1].id, 'jyn'); eq(cs.record.heroes[2].id, 'gaarkhan', 'and the heroes from the organisers, in seat order')
-- One more step: the mission's map area (the mod's own map, agent/modmap.lua) and Buddy's board must be clear of the
-- mod's laid-out cards first. Nobody may be there to do it (an all-Buddy game), so Buddy moves them aside itself,
-- position only, onto one pile, and says so once. Fenn's and Gideon's unused sheets lie under the map, and so does the
-- agenda set Buddy doesn't know; Davith's sheet (z 27) is clear of it and stays.
local fennSheet, gideonSheet, davith = W.heroSheet['Fenn Signis'], W.heroSheet['Gideon Argus'], W.heroSheet['Davith Elso']
local fennRot = fennSheet.rot.y
pub = call{op='public'}
pub = call{op='public'}
local function piled(o) return math.abs(o.pos.x-U.PARK.x)<3 and math.abs(o.pos.z-U.PARK.z)<3 end
assert(piled(fennSheet) and piled(gideonSheet) and piled(W.agendaDeck['Lord Vader\'s Command']), 'moved to the pile beside the organisers')
eq(fennSheet.rot.y, fennRot, 'position only')
assert(not piled(davith), 'a card clear of the map stays where it is')
assert(said('Buddy moved 3 unused cards out of the way of its map and board'), chat())
local n = 0 for _,s in ipairs(W.said) do if string.find(s.text, 'Clear the space', 1, true) then n = n+1 end end
eq(n, 0, 'nobody is asked to clear it')
eq(pub.phase, 'seating', 'the setup is done')
assert(said('The setup is done'), chat())
assert(st().board, 'Buddy\'s board appears now')
eq(pub.modSetup, true, 'the public view says the mod\'s setup is on the table, so the window says start, not choose seats')
has(pub.note, 'The setup is done', 'and the note says start')
-- Start: the campaign the setup built, Aftermath's story card out of the Core story deck, then the grid.
local started = control('start', {campaign={group='friday'}})
eq(started.result, 'applied', tostring(started.reason))
pub = call{op='public'}
eq(pub.phase, 'playing'); eq(pub.mission, 'aftermath'); eq(pub.campaign.group, 'friday')
local story = nil
for _,o in ipairs(W.objects) do if o.type=='Card' and math.abs(o.pos.x-U.SPOTS.story.x)<0.1 and math.abs(o.pos.z-U.SPOTS.story.z)<0.1 then story = o end end
assert(story, 'the Aftermath story card is out beside the story decks')
eq(#W.storyDeck.cards, 2, 'taken from the Core story deck')
-- The mod lays out Aftermath's own map (agent/modmap.lua); once its markers are loose and check out, play starts on it.
eq(#W.loadMaps, 1, 'the mod\'s LoadMap')
W.advance(IAModMap.SETTLE+1)
call{op='public'}
assert(said('Aftermath is on the mod\'s own map'), chat())
-- What the Rebels see never names the agenda sets.
local _, praw = call{op='public'}
local _, rraw = view('Red')
for name in pairs(W.agendaDeck) do hasnt(praw, name, 'the public view'); hasnt(rraw, name, 'Red\'s view') end
print('Imperial Assault setup step tests passed')

-- As left live on 17 November (7f607b5): the sheet loose on the right of the mat, upside down, and the class deck Buddy
-- took out on the left of the mat. Buddy re-seats the sheet, puts the class deck back in the mod's bag (the mod's Spawn
-- takes it only from there), then presses the button.
fresh({modSetup='choosing', unused=false})
call{op='seats', assign={Blue='person', Red='buddy'}}
control('options', {heroes={Red='gaarkhan'}})
local m2 = W.byGuid[U.MATS.Red.guid]
local g = W.heroSheet['Gaarkhan']
g.pos = {x=m2.pos.x+14, y=0.3, z=m2.pos.z+3}; g.rot = {x=0, y=180, z=0}
local bag = W.byGuid[U.CLASS_BAG]
local out = bag.takeObject({guid='cd-gaarkhan', position={x=m2.pos.x-15, y=1, z=m2.pos.z}})
eq(#bag.contents, 5)
call{op='public'}
assert(near(g, slotAt(m2, -0.025, -1.062)) and upright(g), 'Buddy re-seats its own hero sheet')
call{op='public'}
eq(#bag.contents, 6, 'and puts the class deck it had taken back into the mod\'s bag')
eq(W.byGuid['cd-gaarkhan'], nil)
call{op='public'}
eq(#W.spawns, 1, 'then presses the button'); assert(W.byGuid['cd-gaarkhan'], 'and the mod brings the deck out itself')
-- Back to the main table: Blue is a person. They drag Jyn, not the Fenn Buddy was started with. The table wins, and
-- Buddy says so; their sheet is snapped into the slot, and Buddy reminds them to press the button on it.
print('Imperial Assault setup re-seat tests passed')

-- With only people at the Rebel seats, a person chooses the four greens --------------------------------------------------
fresh({modSetup='choosing', unused=false})
call{op='seats', assign={Blue='person', Red='person'}}
control('options', {campaign={group='pairs'}})
W.drag('Fenn Signis', 'Blue'); W.drag('Diala Passil', 'Red')
call{op='public'}
W.press('Fenn Signis', 'Blue'); W.press('Diala Passil', 'Red')
call{op='public'}
act('Black'); act('Black')
pub = call{op='public'}
eq(pub.waitingFor[1].seat, 'Blue', 'the first person chooses the greens')
local blue = view('Blue')
eq(blue.legalActions[1].kind, 'green')
for i=1,4 do eq(control('answer', {seat='Blue', option=1}).result, 'applied', 'green '..i) end
assert(st().setup.campaign, 'the campaign record is built')
local greens = {}
for _,id in ipairs(st().setup.campaign.record.sideDeck) do greens[id] = true end
local allies, twice = {}, false
for _,sm in ipairs(IACampaignCards.core.sideMissions) do
  if sm.deck=='green' and greens[sm.mission] and sm.ally then if allies[sm.ally] then twice = true end; allies[sm.ally] = true end
end
eq(twice, false, 'never two greens for the same ally')
call{op='public'} -- (Buddy moves the unused cards under the mod's map out of the way)
eq(call{op='public'}.phase, 'seating', 'and the setup is done')
print('Imperial Assault setup green choice tests passed')

-- Joining mid-setup: the heroes already on the organisers set the seats; no --heroes needed -----------------------------
fresh({modSetup='choosing', unused=false})
W.drag('Fenn Signis', 'Blue'); W.drag('Mak Eshkarey', 'Green')
pub = call{op='public'}
W.press('Fenn Signis', 'Blue'); W.press('Mak Eshkarey', 'Green')
pub = call{op='public'}
eq(st().seats[2].controller, 'person'); eq(st().seats[2].hero, 'fenn')
eq(st().seats[4].controller, 'person'); eq(st().seats[4].hero, 'mak')
assert(said('Blue has a hero sheet on its organiser, so it is a person\'s seat.'), chat())
-- A single mission (no campaign): the Empire's campaign steps are not needed.
pub = call{op='public'} -- (Buddy clears the map's space)
eq(pub.phase, 'seating', 'heroes placed and nothing else asked: ready')
eq(control('start').result, 'applied')
eq(call{op='public'}.mission, 'aftermath')
print('Imperial Assault setup joining tests passed')

-- After the mod's setup (its help menu gone), with the class and agenda already on the Imperial playmat ------------------
fresh({modSetup='done', unused=false})
W.drag('Fenn Signis', 'Blue'); W.drag('Gaarkhan', 'Red')
call{op='public'}
W.press('Fenn Signis', 'Blue'); W.press('Gaarkhan', 'Red')
pub = call{op='public'}
pub = call{op='public'} -- (Buddy clears the map's space)
eq(pub.phase, 'seating')
eq(control('start').result, 'applied')
print('Imperial Assault setup after-setup tests passed')

-- A table without the mod's setup objects keeps the old seating (the other suites rely on it) -----------------------------
fresh()
eq(call{op='public'}.phase, 'seating')

-- The request budget: every request runs on TTS's main thread, so a steady request may not walk the table -----------------
-- Seen live on 17 November 2026: with all eight expansions laid out, each request scanned every object and TTS was pinned
-- at a core, too slow to drag a card. Against a table of 1,500 more objects: no getObjects scan per request after the
-- first, a few dozen object reads at most, and little Lua time. (Time here is Fengari's, as a guide.)
local function budget(label, req, n, maxReads, maxMs)
  W.calls.scan, W.calls.reads = 0, 0
  -- Only the table's side is timed: TTSBuddy.handle, as TTS runs it (not this test's encoding and decoding).
  local spent = 0
  for i=1,n do
    calls = calls+1
    req.protocol, req.callId = 2, calls
    local text = J.encode(req)
    local t0 = os.clock()
    TTSBuddy.handle(text)
    spent = spent+(os.clock()-t0)
    W.frame()
  end
  local reads, ms = W.calls.reads/n, spent/n*1000
  eq(W.calls.scan, 0, label..': no scan of every object per request')
  assert(reads<=maxReads, label..': '..reads..' object reads a request (at most '..maxReads..')')
  assert(ms<=maxMs, label..': '..string.format('%.1f', ms)..' ms of Lua a request (at most '..maxMs..')')
end
fresh({modSetup='choosing', filler=1500})
call{op='seats', assign={Blue='person', Red='buddy'}}
control('options', {heroes={Red='gaarkhan'}, campaign={group='budget'}})
call{op='public'}
budget('setup: public', {op='public'}, 10, 60, 15)
budget('setup: Red\'s view', {op='view', seat='Red'}, 10, 60, 15)
budget('setup: Black\'s view', {op='view', seat='Black'}, 10, 60, 15)
-- Still seen at once: a person drags a hero sheet onto their organiser.
W.drag('Jyn Odan', 'Blue')
call{op='public'}
eq(st().seats[2].hero, 'jyn', 'the drag is read without a scan')
-- A full scan comes back now and then (new objects, deleted cards), never every request.
W.calls.scan = 0
W.advance(U.RESCAN+1)
call{op='public'}
eq(W.calls.scan, 1, 'one scan after the rescan interval')
-- The play phase, with Buddy's grid, pawns and board out: answers come from the state, cached for an unchanged table.
fresh({filler=1500})
call{op='seats', assign={Blue='person', Red='buddy'}}
eq(control('start', {seed=3}).result, 'applied')
call{op='public'}
budget('play: public', {op='public'}, 10, 20, 10)
budget('play: Red\'s view', {op='view', seat='Red'}, 10, 20, 10)
budget('play: Black\'s view', {op='view', seat='Black'}, 10, 20, 10)
print('Imperial Assault setup tests passed')

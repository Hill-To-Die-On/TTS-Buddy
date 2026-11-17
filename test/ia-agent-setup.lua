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
has(chat(), 'Ticked now: The Bespin Gambit', 'and says what is ticked')
local refused = control('start')
eq(refused.result, 'rejected'); has(refused.reason, 'setup isn\'t finished')
eq(st().board, nil, 'no board while the setup is under way'); eq(#W.spawned, 0, 'nothing of Buddy\'s on the table')
eq(#pub.waitingFor, 0, 'nobody is waited for: the mod\'s menu is the people\'s')
print('Imperial Assault setup menu tests passed')

-- The cards laid out: heroes on the organisers, the Empire's class and agenda, the greens, the side deck -----------------
fresh({modSetup='choosing'})
local greys0 = #W.sideDeck.grey.cards
call{op='seats', assign={Blue='person', Red='buddy'}}
eq(control('options', {heroes={Blue='fenn', Red='gaarkhan'}, campaign={group='friday'}, seed=5}).result, 'applied')
pub = call{op='public'}
eq(pub.phase, 'setup')
assert(said('Step 2'), 'it guides the hero step')
-- Red (a Rebel Buddy) takes its own hero, the one it was started with, through the mod's components.
eq(pub.waitingFor[1].seat, 'Red'); eq(pub.waitingFor[1].kind, 'decision')
local red = view('Red')
eq(red.legalActions[1].kind, 'hero'); has(red.legalActions[1].label, 'Gaarkhan')
eq(act('Red').result, 'applied')
assert(onMat(W.heroSheet['Gaarkhan'], 'Red'), 'Gaarkhan\'s sheet is on the Red organiser')
eq(#W.byGuid[U.CLASS_BAG].contents, 5, 'its class deck came out of the mod\'s bag')
local classDeck = W.byGuid['cd-gaarkhan']
assert(classDeck and onMat(classDeck, 'Red'), 'beside it on the organiser')
assert(said('Red (Buddy, Gaarkhan) takes Gaarkhan'), chat())
-- Blue is a person: they drag Jyn, not the Fenn Buddy was started with. The table wins, and Buddy says so.
pub = call{op='public'}
has(pub.note, 'Blue: drag your hero sheet')
W.drag('Jyn Odan', 'Blue')
pub = call{op='public'}
assert(said('The Blue organiser has Jyn Odan, not Fenn Signis'), chat())
eq(st().seats[2].hero, 'jyn')
-- The Empire's class: a lettered question for Black, the rules-based answer Military Might; it is open information.
eq(pub.waitingFor[1].seat, 'Black')
local black = view('Black')
eq(black.question.kind, 'setup'); eq(#black.question.options, 3); eq(black.question.answer, 'A')
has(black.question.options[1].text, 'Military Might')
eq(act('Black', nil, black).result, 'applied')
assert(onImperial(W.classDeck.mm), 'the Military Might deck is on the Imperial playmat')
assert(said('The Empire takes the Imperial class Military Might.'))
-- The agenda deck: six Core sets in the time period, face down as one deck; which sets is never said.
black = view('Black')
eq(black.legalActions[1].kind, 'agenda')
eq(act('Black', nil, black).result, 'applied')
local agenda = described('Buddy: agenda deck')
assert(agenda and onImperial(agenda) and agenda.is_face_down, 'one face-down agenda deck on the Imperial playmat')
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
-- One more step: Buddy's map area must be clear of the mod's laid-out cards first.
pub = call{op='public'}
eq(pub.phase, 'setup'); has(pub.note, 'Davith Elso')
assert(said('Before Buddy lays out its map'), chat())
W.heroSheet['Davith Elso'].destruct()
pub = call{op='public'}
eq(pub.phase, 'seating', 'the setup is done')
assert(said('The setup is done'), chat())
assert(st().board, 'Buddy\'s board appears now')
-- Start: the campaign the setup built, Aftermath's story card out of the Core story deck, then the grid.
local started = control('start', {campaign={group='friday'}})
eq(started.result, 'applied', tostring(started.reason))
pub = call{op='public'}
eq(pub.phase, 'playing'); eq(pub.mission, 'aftermath'); eq(pub.campaign.group, 'friday')
local story = nil
for _,o in ipairs(W.objects) do if o.type=='Card' and math.abs(o.pos.x-U.SPOTS.story.x)<0.1 and math.abs(o.pos.z-U.SPOTS.story.z)<0.1 then story = o end end
assert(story, 'the Aftermath story card is out beside the story decks')
eq(#W.storyDeck.cards, 2, 'taken from the Core story deck')
assert(W.lines and #W.lines>100, 'the grid is drawn now')
-- What the Rebels see never names the agenda sets.
local _, praw = call{op='public'}
local _, rraw = view('Red')
for name in pairs(W.agendaDeck) do hasnt(praw, name, 'the public view'); hasnt(rraw, name, 'Red\'s view') end
print('Imperial Assault setup step tests passed')

-- With only people at the Rebel seats, a person chooses the four greens --------------------------------------------------
fresh({modSetup='choosing', unused=false})
call{op='seats', assign={Blue='person', Red='person'}}
control('options', {campaign={group='pairs'}})
W.drag('Fenn Signis', 'Blue'); W.drag('Diala Passil', 'Red')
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
eq(call{op='public'}.phase, 'seating', 'and the setup is done')
print('Imperial Assault setup green choice tests passed')

-- Joining mid-setup: the heroes already on the organisers set the seats; no --heroes needed -----------------------------
fresh({modSetup='choosing', unused=false})
W.drag('Fenn Signis', 'Blue'); W.drag('Mak Eshkarey', 'Green')
pub = call{op='public'}
eq(st().seats[2].controller, 'person'); eq(st().seats[2].hero, 'fenn')
eq(st().seats[4].controller, 'person'); eq(st().seats[4].hero, 'mak')
assert(said('Blue has a hero sheet on its organiser, so it is a person\'s seat.'), chat())
-- A single mission (no campaign): the Empire's campaign steps are not needed.
eq(pub.phase, 'seating', 'heroes placed and nothing else asked: ready')
eq(control('start').result, 'applied')
eq(call{op='public'}.mission, 'aftermath')
print('Imperial Assault setup joining tests passed')

-- After the mod's setup (its help menu gone), with the class and agenda already on the Imperial playmat ------------------
fresh({modSetup='done', unused=false})
W.drag('Fenn Signis', 'Blue'); W.drag('Gaarkhan', 'Red')
pub = call{op='public'}
eq(pub.phase, 'seating')
eq(control('start').result, 'applied')
print('Imperial Assault setup after-setup tests passed')

-- A table without the mod's setup objects keeps the old seating (the other suites rely on it) -----------------------------
fresh()
eq(call{op='public'}.phase, 'seating')
print('Imperial Assault setup tests passed')

-- The Imperial Assault table agent on protocol version 2 (docs/multi-seat.md), tested as the single chunk Buddy's host
-- sends to the game (the bundle from tts/imperial-assault/agent-files.json, passed in by src/run-lua.js) against the
-- fake table in test/fake-imperial-assault.lua.
local bundle = arg and arg[1]
assert(bundle, 'pass the Imperial Assault agent bundle (src/run-lua.js does)')
dofile('test/fake-tts.lua')
dofile('test/fake-imperial-assault.lua')
dofile(bundle)
local J, A, T, P = Workshop.json, IAAgent, IATactics, IAPlay
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function has(text, part, label) assert(type(text)=='string' and string.find(text, part, 1, true), (label or 'text')..' should contain '..part..': '..tostring(text)) end
local function hasnt(text, part, label) assert(not string.find(text, part, 1, true), (label or 'text')..' should not contain '..part) end
local function find(list, pred) for _,a in ipairs(list or {}) do if pred(a) then return a end end end

local W
local calls, biggest = 0, 0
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
  if #raw>biggest then biggest = #raw end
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
  return call{op='act', requestId='a'..calls, seat=seat, matchId=v.matchId, revision=v.revision, actionId=id}
end
local function said(part) for _,s in ipairs(W.said) do if string.find(s.text, part, 1, true) then return true end end return false end
-- The board's buttons: press the one whose label contains part.
local function boardObj() return W.byGuid[st().board] end
local function button(part)
  for i,b in ipairs(boardObj().buttonList) do if string.find(b.label, part, 1, true) and st().buttons[i]~='' then return i end end
end
local function press(colour, part)
  local i = button(part)
  assert(i, 'no button with '..part)
  _G['TTSBuddyIA'..i](boardObj(), colour)
  W.frame()
end
local function labels() local out = {} for i,b in ipairs(boardObj().buttonList) do out[i] = b.label end return table.concat(out, ' | ') end
local function pawn(id) return W.byGuid[st().pieces['figure:'..id]] end
local function dropPawn(id, x, y)
  local p = st().play
  local L = IATable.layoutFor(p)
  local c = IATable.centre(L, IAMap.maps.aftermath, x, y)
  local obj = pawn(id)
  obj.pos = {x=c.x, y=c.y, z=c.z}
end

-- hello -----------------------------------------------------------------------------------------------------------
fresh()
local hello = call{op='hello'}
eq(hello.ok, true); eq(hello.game, 'imperial-assault'); eq(hello.agent, A.VERSION); eq(hello.protocols[1], 2); eq(hello.table.matched, true)
eq(call{op='hello', protocol=1}.ok, true, 'hello answers a version 1 client')
eq(call{op='public', protocol=1}.ok, false)
local okRaise = pcall(TTSBuddy.handle, nil); assert(okRaise, 'never raises')
fresh({bare=true})
local other = call{op='hello'}
eq(other.game, 'unknown'); eq(other.table.matched, false); has(other.table.problems[1], 'is not on the table')
-- After the mod's own setup the expansion bags are destroyed (Done on its expansions menu), and the help menu's own
-- Done destroys the menu too: Buddy must still recognise the table then (found live on 17 November 2026). The fake table
-- has neither the Core Set bag nor the menu; the Imperial playmat, which stays, marks it.
fresh()
eq(W.byGuid[IAProfile.campaignBags[1].guid], nil); eq(W.byGuid[IAProfile.pieces.menu], nil)
local afterSetup = call{op='hello'}
eq(afterSetup.game, 'imperial-assault', 'recognised after the mod\'s setup'); eq(afterSetup.table.matched, true, 'matched after the mod\'s setup')
print('Imperial Assault agent hello tests passed')

-- seats -------------------------------------------------------------------------------------------------------------
fresh()
local seats = call{op='seats'}
eq(#seats.seats, 5); eq(seats.seats[1].colour, 'Black'); eq(seats.seats[1].controller, 'buddy'); eq(seats.seats[1].team, 'empire')
eq(seats.seats[2].hero, 'fenn'); eq(seats.seats[3].hero, 'gaarkhan')
eq(call{op='seats', assign={Black='person'}}.result, 'rejected', 'Black is always Buddy')
eq(call{op='seats', assign={Teal='person'}}.result, 'rejected')
eq(call{op='seats', assign={Blue='robot'}}.result, 'rejected')
eq(call{op='seats', assign={Blue='person'}}.result, 'applied')
call{op='public'}
has(labels(), 'Blue: person'); has(labels(), 'Start the mission')
press('Red', 'Red: empty'); eq(st().seats[3].controller, 'empty', 'only the host chooses seats')
assert(said('Only the host'))
press('Blue', 'Red: empty'); eq(st().seats[3].controller, 'person')
eq(st().seats[5].hero, 'jyn', 'all six Core heroes are offered')
press('Blue', 'Purple hero: Jyn Odan'); eq(st().seats[5].hero, 'mak')
press('Blue', 'Purple hero: Mak'); eq(st().seats[5].hero, nil)
press('Blue', 'Purple hero: none'); eq(st().seats[5].hero, 'diala')
press('Blue', 'Purple hero: Diala'); eq(st().seats[5].hero, 'fenn')
-- On through the rest of the roster's heroes, and past the last one back to none.
for _=1,30 do local h = st().seats[5].hero; if not h then break end; press('Blue', 'Purple hero: '..T.UNITS[h].name) end
eq(st().seats[5].hero, nil, 'past the last hero, none again')
local one = control('start', {seed=1})
eq(one.result, 'applied', 'two heroes chosen')
print('Imperial Assault agent seat tests passed')

-- starting: the map, the pieces, the trackers -------------------------------------------------------------------------
fresh()
call{op='seats', assign={Blue='person', Red='person', Green='empty'}}
local twice = control('start', {seed=3, heroes={Red='fenn'}}); eq(twice.result, 'rejected', tostring(twice.error)); has(twice.reason, 'chosen twice'); eq(st().seats[3].hero, 'gaarkhan', 'a refused start changes no hero')
local started = control('start', {seed=3})
eq(started.result, 'applied')
eq(control('start').result, 'rejected', 'only once')
local pub, raw = call{op='public'}
eq(pub.phase, 'playing'); eq(pub.game, 'imperial-assault'); eq(pub.mission, 'aftermath'); eq(pub.round, 1)
eq(pub.state.threat, 0); eq(pub.state.threatLevel, 2)
eq(#pub.state.figures, 7, 'two heroes and five Imperial figures')
assert(said('Aftermath begins'), 'announced'); assert(said('Mission rule: Rebel figures may attack the terminals'))
assert(said('To win: Every terminal is destroyed'))
-- Buddy's own pieces: a pawn for each figure, a block for each terminal and crate, numbers along two edges.
for _,f in ipairs(pub.state.figures) do assert(pawn(f.id), f.id..' has a pawn') end
eq(pawn('fenn').nickname, 'Fenn Signis'); has(pawn('fenn').description, '0 of 22 damage', 'Fenn\'s 12 health and Legendary\'s 10')
assert(W.named('the terminal 1'), 'terminal markers'); assert(W.named('the terminal 4'))
local texts = 0 for _,o in ipairs(W.spawned) do if o.type=='3DText' then texts = texts+1 end end
eq(texts, 20, '12 column and 8 row numbers')
assert(#W.lines>100, 'the grid is drawn: '..#W.lines..' lines')
-- Where the pawns stand is where the play says.
local L = IATable.layoutFor(st().play)
local fx, fy = IATable.squareAt(L, IAMap.maps.aftermath, pawn('stormtrooper-1').pos)
eq(fx, 2); eq(fy, 4)
-- The mod's trackers were already at threat 0 and round 1: nothing called.
eq(#W.mod.calls, 0)
print('Imperial Assault agent start tests passed')

-- hidden information: no Imperial secret in public or a Rebel view ------------------------------------------------------
local function secretFree(text, label)
  for _,secret in ipairs({'E-Web', 'reserve', 'picks one response', 'reseal', 'Every terminal now has 7'}) do hasnt(text, secret, label) end
end
secretFree(raw, 'the public view')
local _, blueRaw = view('Blue'); secretFree(blueRaw, 'Blue\'s view')
for _,s in ipairs(W.said) do secretFree(s.text, 'chat') end
local black = view('Black')
eq(#black.you.reserved, 3); has(J.encode(black.you), 'E-Web Engineer')
eq(#black.you.events, 2); eq(black.you.events[1].fired, false)
print('Imperial Assault agent hidden information tests passed')

-- the Rebels' turn: who activates, a pawn moved, Done ----------------------------------------------------------------
pub = call{op='public'}
eq(#pub.waitingFor, 2, 'either hero may go first')
eq(pub.waitingFor[1].kind, 'turn')
local blue = view('Blue')
eq(#blue.legalActions, 1); eq(blue.legalActions[1].type, 'activate'); eq(blue.legalActions[1].figure, 'fenn')
eq(#view('Black').legalActions, 0)
eq(act('Blue', blue.legalActions[1].id).result, 'rejected', 'a person seat does not act through act')
has(labels(), 'Activate Fenn Signis'); has(labels(), 'Activate Gaarkhan')
press('Red', 'Activate Fenn'); assert(said('That button is for Blue'))
press('Blue', 'Activate Fenn')
pub = call{op='public'}
eq(pub.turn.seat, 'Blue'); eq(pub.turn.figure, 'Fenn Signis')
has(labels(), 'Done: end this activation')
-- A pawn put down on a square Fenn can reach is read as that move.
local s = st().play.s
local before = s.figures.fenn.x..','..s.figures.fenn.y
local target
for _,c in ipairs(P.legal(st().play)) do if c.type=='move' then local x, y = T.parsePos(c.to); if math.abs(x-s.figures.fenn.x)+math.abs(y-s.figures.fenn.y)>=2 then target = {x, y} break end end end
assert(target, 'a square to move to')
dropPawn('fenn', target[1], target[2])
call{op='public'}
eq(s.figures.fenn.x, target[1], 'Fenn moved'); eq(s.figures.fenn.y, target[2])
assert(said('Fenn Signis moves to '..target[1]..','..target[2]))
eq(s.active.actions, 1, 'a move action spent')
-- A square out of reach: the pawn goes back.
dropPawn('fenn', 12, 8)
call{op='public'}
eq(s.figures.fenn.x, target[1], 'not moved')
assert(said('can\'t reach 12,8'))
local bx, by = IATable.squareAt(L, IAMap.maps.aftermath, pawn('fenn').pos)
eq(bx, target[1], 'the pawn is back'); eq(by, target[2])
-- A held pawn is neither read nor pulled back.
dropPawn('fenn', 1, 2); pawn('fenn').held_by_color = 'Blue'
call{op='public'}
eq(s.figures.fenn.x, target[1]); local hx = IATable.squareAt(L, IAMap.maps.aftermath, pawn('fenn').pos); eq(hx, 1, 'left in the hand')
pawn('fenn').held_by_color = nil
local back = IATable.centre(L, IAMap.maps.aftermath, target[1], target[2]); pawn('fenn').pos = back
eq(control('done', {seat='Red'}).result, 'rejected', 'not Red\'s choice')
eq(control('done', {seat='Blue'}).result, 'applied')
eq(s.active, nil, 'Fenn\'s activation is over')
print('Imperial Assault agent Rebel turn tests passed')

-- the Empire's turn, through act ---------------------------------------------------------------------------------------
pub = call{op='public'}
eq(pub.waitingFor[1].seat, 'Black'); eq(pub.waitingFor[1].kind, 'turn')
eq(pub.note, 'The Empire is choosing.')
black = view('Black')
assert(#black.legalActions>0)
local stale = act('Black', black.legalActions[1].id, {matchId=black.matchId, revision=black.revision-1})
eq(stale.result, 'rejected', 'a stale revision')
eq(act('Black', black.legalActions[1].id, {matchId='nope', revision=black.revision}).result, 'rejected')
local r = act('Black', black.legalActions[1].id, black)
eq(r.result, 'applied'); assert(r.revision>black.revision)
-- Repeating a request ID returns the first answer and does nothing else.
local again = call{op='act', requestId='same-1', seat='Black', matchId=black.matchId, revision=r.revision, actionId=view('Black').legalActions[1].id}
local twice = call{op='act', requestId='same-1', seat='Black', matchId=black.matchId, revision=r.revision, actionId='x'}
eq(twice.result, again.result); eq(twice.revision, again.revision)
print('Imperial Assault agent Imperial turn tests passed')

-- playing on to round 2: the mod's own tracker functions follow ------------------------------------------------------
local function step(limit, stop)
  for _=1,limit do
    if stop() then return true end
    local p = call{op='public'}
    if p.phase~='playing' then return stop() end
    local w = p.waitingFor[1]
    if not w then error('nobody to wait for') end
    if w.seat=='Black' then
      local v = view('Black')
      local pick = v.suggested ~= J.null and v.suggested or v.legalActions[1].id
      eq(act('Black', pick, v).result, 'applied')
    else
      local list = A.legalFor(st(), w.seat)
      local done = find(list, function(a) return a.type=='end' end)
      local activate = find(list, function(a) return a.type=='activate' end)
      if done then eq(control('done', {seat=w.seat}).result, 'applied')
      elseif activate then press(w.seat, activate.label)
      else press(w.seat, list[1].label) end
    end
  end
  return stop()
end
assert(step(200, function() return st().play.s.round>=2 end), 'round 2 reached')
eq(W.mod.round, 2, 'the mod\'s round followed'); eq(W.mod.threat, st().play.s.threat, 'and its threat')
-- Through the mod's quiet setters (no chat line per step, no wrap at round 20 or threat level 6), and the activation
-- icons readied with flipATs at the end of the round; never the panel's clickers.
local modCalls = table.concat(W.mod.calls, ' ')
has(modCalls, 'setRound:2', 'the round set exactly'); has(modCalls, 'flipATs', 'the activation icons readied')
assert(not string.find(modCalls, 'EndofRound', 1, true) and not string.find(modCalls, 'ThreatAdd', 1, true), 'no clicker loops: '..modCalls)
assert(said('Round 1 is over.')); assert(said('Round 2 begins'))
print('Imperial Assault agent round tests passed')

-- Fortified: the door opens, the reserves arrive, the Empire chooses where -----------------------------------------------
local p = st().play
s = p.s
assert(step(60, function() local a = s.active; return P.chooser(p)=='rebel' and not s.pending and not p.decisions[1] and (a==nil or a.figure==nil) end), 'a Rebel to choose')
s.figures.fenn.x, s.figures.fenn.y = 6, 6
if s.groups.fenn.used>=s.groups.fenn.activations then s.groups.fenn.used = 0 end
IATable.sync(st(), Workshop.tts(), p)
press('Blue', 'Activate Fenn')
press('Blue', 'opens the Atrium door')
pub = call{op='public'}
eq(pub.waitingFor[1].seat, 'Black'); eq(pub.waitingFor[1].kind, 'decision')
eq(pub.missionInfo.fired[1], 'The first time the Atrium door opens, the reserves arrive.')
assert(said('reserves arrive'))
local _, pubRaw = call{op='public'}
hasnt(pubRaw, 'yellow 1 point', 'the Empire\'s options stay with Black')
black = view('Black')
eq(black.decision.kind, 'deployPoint'); eq(#black.decision.options, 2)
-- The bigger choice comes as a lettered question too, with Buddy's Imperial player's answer, for a stronger model.
eq(black.question.kind, 'deployPoint'); eq(#black.question.options, 2); eq(black.question.options[1].letter, 'A')
local ai = string.byte(black.question.answer)-64
eq(black.suggested, black.legalActions[ai].id, 'the suggestion is the question\'s answer')
eq(act('Black', black.suggested, black).result, 'applied')
assert(pawn('eweb-1'), 'the E-Web has a pawn')
assert(said('deploys E-Web Engineer at the yellow'))
-- Then where in the Storage Room the reserved Stormtroopers and Officer go.
for _=1,2 do
  black = view('Black')
  eq(black.question.kind, 'deployArea')
  eq(act('Black', black.suggested, black).result, 'applied')
end
assert(pawn('stormtrooper-2-1'), 'the reserved Stormtroopers have pawns now'); assert(pawn('officer-2-1'))
eq(view('Black').you.events[1].fired, true)
print('Imperial Assault agent event tests passed')

-- The Rebels win: terminals destroyed --------------------------------------------------------------------------------------
eq(control('fact', {fact={on='nonsense'}}).result, 'rejected')
eq(control('fact', {fact={on='destroyed', object='terminal-9'}}).result, 'rejected')
for _,id in ipairs({'terminal-1', 'terminal-2', 'terminal-3'}) do eq(control('fact', {fact={on='destroyed', object=id}}).result, 'applied') end
eq(call{op='public'}.phase, 'playing', 'one terminal left')
eq(control('fact', {fact={on='destroyed', object='terminal-4'}}).result, 'applied')
pub = call{op='public'}
eq(pub.phase, 'finished'); eq(pub.winner, 'rebels'); eq(pub.result.ending, 'terminals-destroyed')
assert(find(pub.result.effects, function(e) return e.kind=='missionCard' and e.card=='A New Threat' end))
assert(said('The Rebels win Aftermath'))
assert(not W.named('the terminal 4'), 'destroyed terminals leave the table')
eq(#pub.waitingFor, 0)
eq(pub.campaign, nil, 'a single mission has no campaign')
print('Imperial Assault agent ending tests passed')

-- Three heroes hold Heroic: the table asks a Rebel seat which hero starts with the second activation token ----------------
fresh()
call{op='seats', assign={Blue='person', Red='person', Green='person'}}
eq(control('start', {seed=4}).result, 'applied')
pub = call{op='public'}
eq(pub.waitingFor[1].seat, 'Blue', 'a Rebel seat is asked, so the table never waits for nobody')
eq(pub.waitingFor[1].kind, 'decision')
local startView = view('Blue')
assert(find(startView.legalActions, function(a) return string.find(a.label, 'starts with the second activation token', 1, true) end), 'the choice is offered')
for _,h in ipairs({'fenn', 'gaarkhan', 'diala'}) do eq(st().play.s.figures[h].cards.heroic, true, h..' holds Heroic') end
eq(control('answer', {seat='Blue', option=1}).result, 'applied')
local tokens = 0
for _,h in ipairs({'fenn', 'gaarkhan', 'diala'}) do if st().play.s.groups[h].activations==2 then tokens = tokens+1 end end
eq(tokens, 1, 'one hero starts with it')
eq(call{op='public'}.waitingFor[1].kind, 'turn', 'then the Rebels\' turn')
print('Imperial Assault agent three-hero tests passed')

-- A Rebel Buddy beside a person: its own player, its own view, and a yes before it touches their hero ---------------------
fresh()
call{op='seats', assign={Blue='person', Red='buddy'}}
eq(control('start', {seed=5, heroes={Red='gideon'}}).result, 'applied')
local red = view('Red')
eq(red.legalActions[1].figure, 'gideon'); assert(red.suggested~=nil, 'Buddy\'s Rebel player suggests')
eq(#red.you == nil or next(red.you)==nil, true, 'a Rebel Buddy has no secrets to see')
eq(red.question, nil)
-- Gideon's Command on Fenn moves the person's hero: Buddy asks Blue first.
local p0 = st().play
p0.s.figures.gideon.x, p0.s.figures.gideon.y = 2, 2
p0.s.figures.fenn.x, p0.s.figures.fenn.y = 3, 2
eq(act('Red', find(view('Red').legalActions, function(a) return a.type=='activate' end).id).result, 'applied')
local command = find(view('Red').legalActions, function(a) return a.type=='special' and a.target=='fenn' end)
assert(command, 'Command on Fenn is offered')
eq(command.needsConsentFrom, 'Blue')
local other = find(view('Red').legalActions, function(a) return a.type=='move' end)
eq(other.needsConsentFrom, nil, 'its own moves need nobody\'s yes')
local asked = act('Red', command.id)
eq(asked.result, 'waiting')
pub = call{op='public'}
eq(pub.waitingFor[1].seat, 'Blue'); eq(pub.waitingFor[1].kind, 'consent')
has(pub.note, 'Blue, Red (Buddy, Gideon Argus) asks: Gideon Argus: command on Fenn Signis')
eq(#view('Red').legalActions, 0, 'Red waits for the answer')
local blueAsk = view('Blue')
eq(blueAsk.decision.kind, 'consent'); eq(blueAsk.legalActions[1].answer, 'yes')
has(labels(), 'Yes')
eq(control('no', {seat='Red'}).result, 'rejected', 'only Blue answers')
eq(control('no', {seat='Blue'}).result, 'applied')
assert(said('Blue says no, so Red (Buddy, Gideon Argus) chooses again.'))
assert(not find(view('Red').legalActions, function(a) return a.type=='special' and a.target=='fenn' end), 'it doesn\'t ask the same again')
eq(p0.s.pending, nil, 'nothing happened')
-- A yes: Command goes ahead, and Blue moves Fenn (the ordered hero is its own player's).
fresh()
call{op='seats', assign={Blue='person', Red='buddy'}}
eq(control('start', {seed=5, heroes={Red='gideon'}}).result, 'applied')
p0 = st().play
p0.s.figures.gideon.x, p0.s.figures.gideon.y = 2, 2
p0.s.figures.fenn.x, p0.s.figures.fenn.y = 3, 2
act('Red', find(view('Red').legalActions, function(a) return a.type=='activate' end).id)
eq(act('Red', find(view('Red').legalActions, function(a) return a.type=='special' and a.target=='fenn' end).id).result, 'waiting')
press('Blue', 'Yes')
assert(said('Blue agrees.'))
eq(p0.s.pending.kind, 'order')
pub = call{op='public'}
eq(pub.waitingFor[1].seat, 'Blue', 'Blue moves the ordered Fenn')
print('Imperial Assault agent Rebel Buddy tests passed')

-- Paired hidden-state tests: two tables alike but for the Empire's secrets give a Rebel Buddy the same view and pick -----
local function twin(change)
  fresh()
  call{op='seats', assign={Blue='person', Red='buddy'}}
  eq(control('start', {seed=11, heroes={Red='gaarkhan'}}).result, 'applied')
  st().matchId = 'twin'
  if change then change(st().play) end
  return {red=select(2, view('Red')), pub=select(2, call{op='public'}), black=select(2, view('Black'))}
end
local plain = twin()
local secretive = twin(function(p)
  p.reserve = {'royalGuard', 'royalGuard', 'atst'}
  local m = {}
  for k,v in pairs(p.mission) do m[k] = v end
  m.events = {{id='ambush', when={on='endOfRound', round=2}, text='A hidden squad of Royal Guards ambushes the heroes.', effects={}}}
  p.mission = m
end)
local function same(a, b, label)
  -- Revisions and announcement numbers may differ by setup; everything else must not.
  local function norm(t) return (string.gsub(string.gsub(string.gsub(t, '"revision":%d+', ''), '"seq":%d+', ''), '"callId":%d+', '')) end
  eq(norm(a), norm(b), label)
end
same(plain.red, secretive.red, 'the Rebel Buddy\'s view')
same(plain.pub, secretive.pub, 'the public view')
assert(plain.black~=secretive.black, 'Black\'s view does differ')
hasnt(secretive.red, 'Royal Guard', 'Red\'s view'); hasnt(secretive.red, 'ambush', 'Red\'s view')
-- The Rebel player itself gets a tracker without the unrevealed events.
local pt = P.publicTracker(st().play)
eq(#pt.mission.events, 0); eq(pt.mission.setup.reserved, nil)

-- End to end: two Aftermaths alike but for a rule switched off, an ending an event reveals, a closed deployment point and
-- an event to come. Two Rebel Buddies play from the start through round 1 and its status phase against Buddy's Empire; the start-up chat, every chat
-- line, the public view and every Rebel view are the same at every step.
local function deep(v) if type(v)~='table' then return v end local out = {} for k,x in pairs(v) do out[k] = deep(x) end return out end
local plainAftermath = IAMissions.aftermath
local function kept()
  local m = deep(plainAftermath)
  m.rules[#m.rules+1] = {id='kept-rule', active=false, text='KEPT-RULE: the Empire reinforces for nothing.'}
  m.events[#m.events+1] = {id='kept-event', when={on='endOfRound', round=99}, text='KEPT-EVENT: the hangar doors open.',
    effects={{kind='enableRule', rule='kept-rule'}, {kind='revealEnding', ending='kept-end'}}}
  m.endings[#m.endings+1] = {id='kept-end', winner='imperial', hidden=true, when={on='endOfRound', round=98},
    text='KEPT-END: the Empire wins when the hangar holds.', effects={}}
  m.map.points[#m.map.points+1] = {id='kept-point', kind='deployment', colour='blue', at='11,7', active=false}
  return m
end
local function norm(t) return (string.gsub(string.gsub(string.gsub(t, '"revision":%d+', ''), '"seq":%d+', ''), '"callId":%d+', '')) end
local function playThrough(mission)
  IAMissions.aftermath = mission
  fresh()
  call{op='seats', assign={Blue='buddy', Red='buddy'}}
  eq(control('start', {seed=13, heroes={Blue='fenn', Red='gaarkhan'}}).result, 'applied')
  st().matchId = 'e2e'
  local trail = {}
  local chat = {}
  for i,s in ipairs(W.said) do chat[i] = s.text end
  trail[#trail+1] = 'start-up chat: '..table.concat(chat, '\n')
  for step=1,150 do
    local _, pubRaw = call{op='public'}
    trail[#trail+1] = norm(pubRaw)
    local pb = J.decode(pubRaw)
    if pb.phase~='playing' or pb.round>=2 then break end
    local w = pb.waitingFor[1]
    assert(w, 'someone waits: '..tostring(pb.note))
    local v, vraw = view(w.seat)
    if w.seat~='Black' then trail[#trail+1] = w.seat..': '..norm(vraw) end
    eq(act(w.seat, v.suggested, v).result, 'applied', w.seat..' plays its pick')
  end
  local all = {}
  for i,s in ipairs(W.said) do all[i] = s.text end
  trail[#trail+1] = 'chat: '..table.concat(all, '\n')
  local black = view('Black')
  IAMissions.aftermath = plainAftermath
  return trail, black
end
local plainTrail = playThrough(plainAftermath)
local keptTrail, keptBlack = playThrough(kept())
assert(#plainTrail>10, 'a real play: '..#plainTrail..' steps')
eq(#keptTrail, #plainTrail, 'the same number of steps')
for i=1,#plainTrail do eq(keptTrail[i], plainTrail[i], 'step '..i) end
for _,line in ipairs(keptTrail) do
  for _,secret in ipairs({'KEPT-RULE', 'KEPT-EVENT', 'KEPT-END', 'kept-point', 'kept-rule', 'kept-end'}) do hasnt(line, secret, 'what the Rebels see') end
end
-- Black alone knows what is kept back.
eq(keptBlack.you.keptRules[1].id, 'kept-rule'); eq(keptBlack.you.keptEndings[1].id, 'kept-end')
print('Imperial Assault agent end-to-end paired tests passed')
print('Imperial Assault agent paired hidden-state tests passed')

-- The campaign: a new one for a play group, Aftermath, both upgrade stages, then the next mission ------------------------
fresh()
call{op='seats', assign={Blue='person', Red='buddy'}}
eq(control('start', {seed=21, heroes={Red='gaarkhan'}, campaign={group='friday'}}).result, 'applied')
pub = call{op='public'}
eq(pub.phase, 'playing', 'the introduction is the only mission, so it starts'); eq(pub.mission, 'aftermath')
eq(pub.campaign.group, 'friday'); eq(pub.campaign.step, 'playing'); eq(#pub.campaign.heroes, 2)
assert(said('A new Core campaign begins for friday.'))
local _, praw = call{op='public'}
hasnt(praw, 'agendaHand', 'the public view'); hasnt(praw, 'sideDeck', 'the public view')
local _, rraw = view('Red'); hasnt(rraw, 'agendaHand', 'the Rebel Buddy\'s view'); hasnt(rraw, 'sideDeck', 'the Rebel Buddy\'s view')
-- Black's view carries the campaign record only when the campaign keeper asks for it, to save: every other view of
-- Black's stays small (the overnight run's Under Siege, item 10).
local bv = view('Black'); eq(bv.you.record, nil, 'not in every view of Black\'s')
bv = call{op='view', seat='Black', record=true}; has(bv.you.record, 'agendaHand', 'Black carries the record to save when asked')
-- Black's pick is worked out once a revision: asked again (a retry after a timeout), it comes back without the work.
do
  local plain, n = IAImperial.choose, 0
  IAImperial.choose = function(...) n = n+1; return plain(...) end
  local a1 = view('Black'); local a2 = view('Black')
  IAImperial.choose = plain
  eq(a1.suggested, a2.suggested, 'the same pick')
  assert(n<=1, 'worked out once a revision, not each time it is asked: '..n)
end
-- A reply too big for Buddy's bridge (64 KB) comes back as a short error that says so, instead of never arriving.
do
  local limit = IAAgent.MAX_REPLY
  IAAgent.MAX_REPLY = 2000
  local res = J.decode(TTSBuddy.handle(J.encode({protocol=2, op='view', seat='Black', callId='big'})))
  IAAgent.MAX_REPLY = limit
  eq(res.ok, false, 'an error, not a reply the bridge would drop'); has(res.error, 'too large'); eq(res.callId, 'big')
  assert(said('too large'), 'and said at the table')
end
-- A request that takes long is said at the table, once for its kind and revision, so a stall can be told apart.
do
  local slow = IAAgent.SLOW
  IAAgent.SLOW = -1
  call{op='public'}; call{op='public'}
  IAAgent.SLOW = slow
  local n = 0 for _,s in ipairs(W.said) do if string.find(s.text, 'seconds to answer', 1, true) then n = n+1 end end
  eq(n, 1, 'said once')
end
-- The heroes bring their cards from the record: class cards and the Legendary reward of a two-hero campaign.
for _,h in ipairs(st().campaign.record.heroes) do
  local f = st().play.s.figures[h.id]
  eq(f.cards.legendary, true, h.id..' holds Legendary from the record')
  for _,c in ipairs(h.classCards) do eq(f.cards[c], true, h.id..' holds '..c) end
end
for _,id in ipairs({'terminal-1', 'terminal-2', 'terminal-3', 'terminal-4'}) do control('fact', {fact={on='destroyed', object=id}}) end
pub = call{op='public'}
eq(pub.phase, 'campaign'); assert(said('The result is in the campaign log.'))
eq(pub.campaign.played[1].mission, 'aftermath'); eq(pub.campaign.played[1].winner, 'rebel')
assert(pub.campaign.credits>=200, 'the Rebels\' credits: '..pub.campaign.credits)
assert(not pawn('fenn'), 'the map is cleared between missions')
-- Paired at the stage: the Empire's hand, its deck, the side-mission deck and the random state changed, and the public
-- view, the Rebel Buddy's view and its pick stay the same.
do
  local function snapshot()
    local _, pr = call{op='public'}
    local rv, rr = view('Red')
    return {pub=norm(pr), red=norm(rr), pick=tostring(rv.suggested)..' '..tostring(rv.reason)}
  end
  local before = snapshot()
  local r = st().campaign.record
  local saved = {hand=r.imperial.agendaHand, deck=r.imperial.agendaDeck, side=r.sideDeck, rng=r.rng}
  local function reversed(list) local out = {} for i=#(list or {}),1,-1 do out[#out+1] = list[i] end return out end
  r.imperial.agendaHand = {'kept-agenda-card'}
  r.imperial.agendaDeck = reversed(saved.deck)
  r.sideDeck = reversed(saved.side)
  r.rng = (type(saved.rng)=='number') and saved.rng+12345 or saved.rng
  local after = snapshot()
  r.imperial.agendaHand, r.imperial.agendaDeck, r.sideDeck, r.rng = saved.hand, saved.deck, saved.side, saved.rng
  eq(after.pub, before.pub, 'the public view at the stage')
  eq(after.red, before.red, 'the Rebel Buddy\'s view at the stage')
  eq(after.pick, before.pick, 'and its pick')
  hasnt(after.red, 'kept-agenda-card'); hasnt(after.pub, 'kept-agenda-card')
end
local reasons, imperialMoves, steps = 0, 0, 0
local blackPicks = {}
local function stageLoop(limit)
  for _=1,limit do
    local pb = call{op='public'}
    if pb.phase~='campaign' or pb.campaign.need~=nil then return pb end
    local w = pb.waitingFor[1]
    assert(w, 'someone waits in the campaign: '..pb.note)
    steps = steps+1
    if w.seat=='Black' or w.seat=='Red' then
      local v = view(w.seat)
      assert(v.suggested~=nil, w.seat..' has a pick')
      if w.seat=='Red' then assert(v.reason, 'a Rebel Buddy says why'); reasons = reasons+1 else imperialMoves = imperialMoves+1 end
      if w.seat=='Black' then for _,a in ipairs(v.legalActions) do if a.id==v.suggested then blackPicks[#blackPicks+1] = a end end end
      if w.seat=='Black' then eq(v.question and v.question.kind or 'stage', 'stage') end
      local r = act(w.seat, v.suggested, v)
      if r.result=='waiting' then
        eq(call{op='public'}.waitingFor[1].kind, 'consent')
        eq(control('yes', {seat='Blue'}).result, 'applied')
      else eq(r.result, 'applied') end
    elseif w.kind=='consent' then eq(control('yes', {seat=w.seat}).result, 'applied')
    else
      local list = A.legalFor(st(), w.seat)
      local n = 1
      for i,a in ipairs(list) do if string.find(a.label, '^Done') or string.find(a.label, '^Play ') then n = i end end
      eq(control('answer', {seat=w.seat, option=n}).result, 'applied')
    end
  end
  return call{op='public'}
end
local classBefore = #call{op='public'}.campaign.imperial.classCards
pub = stageLoop(80)
assert(reasons>0 or said('Gaarkhan'), 'the Rebel Buddy chose for its own hero')
assert(said('Red (Buddy, Gaarkhan): Gaarkhan takes') or said('Red (Buddy, Gaarkhan) asks:'), 'and said what and why, or asked first')
eq(pub.phase, 'campaign'); assert(pub.campaign.need, 'the next mission is waiting to be loaded')
local stageChat = table.concat((function() local t = {} for i,s in ipairs(W.said) do t[i] = s.text end return t end)(), '\n')
hasnt(stageChat, 'agenda card', 'the Empire\'s purchases stay secret')
hasnt(stageChat, 'nothing to buy', 'the Empire\'s last step reads as a choice, whether or not it had any')
-- Names, never ids, for the people at the table: no step, card or mission id (camelCase or a hyphenated mission id).
for line in string.gmatch(stageChat, '[^\n]+') do
  assert(not string.find(line, '%f[%w]%l+%u%l'), 'an id in the chat: '..line)
  assert(not string.find(line, 'mission: %l+%-%l'), 'a mission id in the chat: '..line)
end
has(stageChat, 'Now: the Rebel upgrades', 'where the campaign stands, in words')
-- The mod's Rebel Credits and Rebel XP trackers follow the record through the stage (setCredits, setXP; the mod's XP
-- is one number for the party: the heroes' unspent XP together).
local rec = st().campaign.record
local partyXP = 0 for _,h in ipairs(rec.heroes) do partyXP = partyXP+(h.xp or 0) end
eq(W.mod.credits, rec.credits, 'the mod\'s credits tracker'); eq(W.mod.xp, partyXP, 'the mod\'s XP tracker')
-- Imperial class cards are open information (Rules Reference Guide): each one Black takes is said, and the class, XP
-- and class cards of the Empire are in the public campaign view. Agenda cards are not.
local classTaken = 0
for _,a in ipairs(blackPicks) do
  if a.kind=='classCard' then classTaken = classTaken+1; has(stageChat, 'The Empire: '..a.label..'.', 'the class card is said') end
end
local pubImperial = call{op='public'}.campaign.imperial
assert(pubImperial and pubImperial.class, 'the class of the Empire is public')
eq(#pubImperial.classCards, classBefore+classTaken, 'and its class cards, the ones it started with and the ones it took')
eq(pubImperial.agendaHand, nil); eq(pubImperial.agendaDeck, nil)
-- The Node side sends the mission's two files, then continue.
local need = pub.campaign.need
eq(control('continue').result, 'rejected', 'not on the table yet')
dofile('tts/imperial-assault/missions/'..need..'.lua')
dofile('tts/imperial-assault/maps/'..IAMissions[need].map.grid..'.lua')
local cont = control('continue'); eq(cont.result, 'applied', tostring(cont.reason)..' / '..table.concat((function() local t = {} for i=math.max(1,#W.said-3),#W.said do t[#t+1] = W.said[i].text end return t end)(), ' | '))
pub = call{op='public'}
eq(pub.phase, 'playing'); eq(pub.mission, need)
eq(pub.state.threatLevel, IACampaigns.core.stages[pub.campaign.stage].threatLevel, 'the campaign\'s threat level')
-- A saved record carries on: a fresh table started from Black's record plays the same mission.
local saved = J.decode(call{op='view', seat='Black', record=true}.you.record)
fresh()
call{op='seats', assign={Blue='person', Red='buddy'}}
eq(control('start', {campaign={group='friday', record=saved}}).result, 'applied')
pub = call{op='public'}
eq(pub.phase, 'playing'); eq(pub.mission, need)
eq(st().seats[3].hero, 'gaarkhan', 'the heroes come from the record')
assert(said('Buddy carries on the campaign for friday.'))
fresh()
call{op='seats', assign={Blue='person', Red='buddy', Green='person'}}
local wrong = control('start', {campaign={group='friday', record=saved}})
eq(wrong.result, 'rejected'); has(wrong.reason, 'seat one for each hero')
print('Imperial Assault agent campaign tests passed')

-- Buddy's Imperial player, pause, cleanup ------------------------------------------------------------------------------
fresh()
call{op='seats', assign={Blue='person', Red='person'}}
eq(control('start', {seed=5}).result, 'applied')
press('Blue', 'Activate Fenn'); eq(control('done', {seat='Blue'}).result, 'applied')
black = view('Black')
assert(black.suggested~=nil, 'IAImperial suggests')
assert(find(black.legalActions, function(a) return a.id==black.suggested end), 'one of the legal actions')
eq(control('takeover', {seat='Black'}).result, 'rejected')
eq(control('pause').result, 'applied'); eq(call{op='public'}.status, 'paused')
eq(act('Black', view('Black').legalActions[1] and view('Black').legalActions[1].id or 'x').result, 'rejected', 'paused')
eq(control('resume').result, 'applied')
local lines = #W.lines
eq(control('cleanup').result, 'applied')
eq(#W.lines, 0, 'the mod\'s own lines (none here) are back')
assert(not pawn('fenn'), 'pawns removed'); eq(st().board, nil)
assert(lines>0)
-- A layout from a live measurement: turned a quarter, Buddy's lines and markers left out (the mod's own map shows
-- the squares), its pawns still placed and read on the turned grid.
local grid = IAMap.maps.aftermath
local turned = {origin={x=10, z=-4}, square=1.5, y=1.4, rotation=90}
for _,sq in ipairs({{1, 1}, {12, 8}, {3, 7}}) do
  local c = IATable.centre(turned, grid, sq[1], sq[2])
  local x, y = IATable.squareAt(turned, grid, c)
  eq(x, sq[1], 'a turned square reads back'); eq(y, sq[2])
end
local a, b = IATable.centre(turned, grid, 1, 1), IATable.centre(turned, grid, 2, 1)
assert(math.abs(a.x-b.x)<0.01 and math.abs(math.abs(a.z-b.z)-1.5)<0.01, 'a quarter turn runs the columns along z')
fresh()
call{op='seats', assign={Blue='person', Red='person'}}
eq(control('layout', {origin={x=10, z=-4}, square=1.5, rotation=90, lines=false, markers=false}).result, 'applied')
eq(control('layout', {rotation=45}).result, 'rejected', 'quarter turns only')
eq(control('start', {seed=6}).result, 'applied')
eq(#W.lines, 0, 'no lines of Buddy\'s over the mod\'s map')
assert(not W.named('the terminal 1'), 'no markers of Buddy\'s either')
assert(pawn('fenn'), 'pawns still go on')
local L2 = IATable.layoutFor(st().play)
local px, py = IATable.squareAt(L2, grid, pawn('stormtrooper-1').pos)
eq(px, 2); eq(py, 4)
eq(control('layout', {square=2}).result, 'rejected', 'not during a mission')
-- An all-Buddy stage between missions (the overnight run): each Rebel Buddy takes its own hero's class cards before the
-- class card part ends (a done there ends it for every hero), and says what its done means.
fresh()
call{op='seats', assign={Blue='buddy', Red='buddy'}}
eq(control('start', {campaign={group='allbuddy'}, heroes={Blue='fenn', Red='gaarkhan'}}).result, 'applied')
do
  local r = st().campaign.record
  IATable.clear(st(), Workshop.tts())
  st().play, st().phase = nil, 'campaign'
  r.step, r.part, r.current = 'rebelUpgrade', 'rebelUpgrade', nil
  r.upgrade = {side='rebel', phase='class'}
  for _,h in ipairs(r.heroes) do h.xp = 1 end
  A.bump(st())
  for _=1,20 do
    if not (r.upgrade and r.upgrade.phase=='class') then break end
    local w = call{op='public'}.waitingFor[1]
    if not w then break end
    local v = view(w.seat)
    eq(act(w.seat, v.suggested, v).result, 'applied')
  end
  for _,h in ipairs(r.heroes) do eq(h.xp, 0, h.id..' took a class card before the class card part ended') end
  assert(said('No more class cards for me: on to the Items.'), 'a done in the class card part says so')
end
-- Without the mod's tracker functions nothing breaks.
fresh({noTrackers=true})
call{op='seats', assign={Blue='person', Red='person'}}
eq(control('start', {seed=2}).result, 'applied')
print('Imperial Assault agent hook and cleanup tests passed')
assert(biggest<48000, 'every response stays under 48 KB: '..biggest)
print('Imperial Assault agent tests passed')

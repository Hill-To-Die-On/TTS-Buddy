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
eq(pawn('fenn').nickname, 'Fenn Signis'); has(pawn('fenn').description, '0 of 12 damage')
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
has(table.concat(W.mod.calls, ' '), 'EndofRound:Black', 'called as Black')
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
assert(pawn('stormtrooper-reserve-3-1'), 'the reserved Stormtroopers have pawns now')
eq(act('Black', black.decision.options[1].id, black).result, 'applied')
assert(pawn('eweb-reserve-1-1'), 'the E-Web has a pawn')
assert(said('deploys E-Web Engineer at the yellow 1 point, focused'))
eq(view('Black').you.events[1].fired, true)
print('Imperial Assault agent event tests passed')

-- The Rebels win: terminals destroyed, then the campaign hook -------------------------------------------------------------
eq(control('campaign', {prompt='x', choices={{id='a', label='A'}}}).result, 'rejected', 'only after a mission')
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
eq(control('campaign', {id='stage-1', prompt='Choose a reward to buy.', choices={{id='rifle', label='A blaster rifle'}, {id='none', label='Nothing'}}}).result, 'applied')
pub = call{op='public'}
eq(pub.campaign.prompt, 'Choose a reward to buy.'); eq(pub.waitingFor[1].kind, 'campaign'); eq(pub.waitingFor[1].seat, 'Blue')
has(labels(), 'A blaster rifle')
press('Blue', 'A blaster rifle')
pub = call{op='public'}
eq(pub.campaign.answer, 1); eq(#pub.waitingFor, 0)
eq(control('answer', {option=2}).result, 'rejected', 'answered once')
print('Imperial Assault agent campaign hook tests passed')

-- Buddy's Imperial player hook, pause, cleanup -------------------------------------------------------------------------
fresh()
call{op='seats', assign={Blue='person', Red='buddy'}}
eq(control('start', {seed=5}).result, 'applied')
-- Red is a Buddy: it may act for Gaarkhan.
local red = view('Red'); eq(red.legalActions[1].figure, 'gaarkhan')
eq(act('Red', red.legalActions[1].id, red).result, 'applied')
local endIt = find(view('Red').legalActions, function(a) return a.type=='end' end)
eq(act('Red', endIt.id).result, 'applied')
IAPlayer = {choose=function(state, tracker, v) assert(state.figures and tracker.mission and v.side=='imperial'); return v.legal[#v.legal] end}
black = view('Black')
eq(black.suggested, black.legalActions[#black.legalActions].id, 'the Imperial player\'s pick is offered')
IAPlayer = nil
eq(view('Black').suggested, nil)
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
-- Without the mod's tracker functions nothing breaks.
fresh({noTrackers=true})
call{op='seats', assign={Blue='person', Red='person'}}
eq(control('start', {seed=2}).result, 'applied')
print('Imperial Assault agent hook and cleanup tests passed')
assert(biggest<48000, 'every response stays under 48 KB: '..biggest)
print('Imperial Assault agent tests passed')

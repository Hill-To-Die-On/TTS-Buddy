-- The Imperial Assault table agent and the mod's own 3D map (tts/imperial-assault/agent/modmap.lua): the mission loaded
-- through the mod's LoadMap from its story card, guarded against a second load, checked against Buddy's grid once the
-- markers come loose, and played on with the D3 layout (lines and markers off); Buddy's own grid when it doesn't fit.
-- Run by src/run-lua.js with the agent bundle.
local bundle = arg and arg[1]
assert(bundle, 'pass the Imperial Assault agent bundle (src/run-lua.js does)')
dofile('test/fake-tts.lua')
dofile(bundle)
dofile('test/fake-imperial-assault.lua')
local J, A, U, MM = Workshop.json, IAAgent, IASetup, IAModMap
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function has(text, part, label) assert(type(text)=='string' and string.find(text, part, 1, true), (label or 'text')..' should contain '..part..': '..tostring(text)) end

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
  local res = J.decode(TTSBuddy.handle(J.encode(req)))
  W.frame()
  return res
end
local function st() return TTSBuddy.imperialAssault end
local function control(command, extra)
  local req = {op='control', requestId='c'..calls..'-'..command, command=command}
  for k,v in pairs(extra or {}) do req[k] = v end
  return call(req)
end
local function chat() local t = {} for i,s in ipairs(W.said) do t[i] = s.text end return table.concat(t, '\n') end
local function said(part) return string.find(chat(), part, 1, true)~=nil end
-- A set-up table: the mod's help menu gone, Fenn on Blue's organiser and Gaarkhan on Red's, both set out.
local function setUp(opts)
  opts.modSetup, opts.unused = 'done', false
  fresh(opts)
  call{op='seats', assign={Blue='person', Red='person'}}
  W.drag('Fenn Signis', 'Blue'); W.drag('Gaarkhan', 'Red')
  call{op='public'}
  W.press('Fenn Signis', 'Blue'); W.press('Gaarkhan', 'Red')
  for _=1,3 do call{op='public'} end
  eq(call{op='public'}.phase, 'seating', 'the setup is done')
end

-- The mission on the mod's own map ---------------------------------------------------------------------------------------
setUp({})
eq(control('start').result, 'applied')
eq(#W.loadMaps, 1, 'the mod\'s LoadMap ran once'); eq(W.loadMaps[1].name, 'Aftermath'); eq(W.loadMaps[1].colour, 'Black')
eq(#W.storyDeck.cards, 2, 'from the Aftermath story card, taken out of the Core story deck')
local pub = call{op='public'}
eq(pub.phase, 'playing'); eq(#pub.waitingFor, 0, 'nobody chooses while the map comes loose')
has(pub.note, 'Buddy checks it before play')
local pawns = 0 for _,o in ipairs(W.spawned) do if o.type=='PlayerPawn' then pawns = pawns+1 end end
eq(pawns, 0, 'no pieces of Buddy\'s yet')
-- A second start, or a reattach, never lays a second copy (LoadMap has no guard of its own).
eq(MM.start(st(), Workshop.tts(), st().play), true); eq(#W.loadMaps, 1, 'not loaded twice')
-- About 500 frames later the markers are loose: checked against the grid, then played on.
W.advance(MM.SETTLE+1)
pub = call{op='public'}
assert(said('Aftermath is on the mod\'s own map: 7 of 7 terminals and crates on their squares'), chat())
local L = st().play.layout
assert(L and L.square==6 and L.origin.x==-1.5 and L.origin.z==-0.5 and L.lines==false and L.markers==false, 'the D3 layout, lines and markers off')
eq(st().modPieces['terminal-1']~=nil, true, 'the mod\'s terminals are known by the mission\'s ids')
assert(#pub.waitingFor>0, 'then play starts')
-- Fenn's piece is the figure Fenn's sheet put out (agent/modfigures.lua), moved onto the mod's map.
local fenn = W.byGuid[st().pieces['figure:fenn'] or '']
assert(fenn and fenn.description=='Token', 'a piece for Fenn on the mod\'s map')
local f = st().play.s.figures.fenn
local c = IATable.centre(L, IAMap.maps.aftermath, f.x, f.y)
assert(math.abs(fenn.pos.x-c.x)<0.01 and math.abs(fenn.pos.z-c.z)<0.01, 'on its square of the mod\'s map')
local blocks = 0 for _,o in ipairs(W.spawned) do if o.type=='BlockSquare' and string.find(o.nickname or '', 'terminal') then blocks = blocks+1 end end
eq(blocks, 0, 'no markers of Buddy\'s: the mod\'s terminals are there')
eq(#(W.lines or {}), 0, 'no grid lines of Buddy\'s')
-- The mod's own pieces follow the mission: a destroyed terminal and an open door go off the map; a door shut again
-- comes back where it stood. The door is matched to the mission's door by where it stands.
local p0 = st().play
eq(st().modPieces['atrium-door']~=nil, true, 'the mod\'s door is the Atrium door')
local term, door = W.byGuid[st().modPieces['terminal-1']], W.byGuid[st().modPieces['atrium-door']]
local termAt, doorAt = {x=term.pos.x, z=term.pos.z}, {x=door.pos.x, z=door.pos.z}
local function away(o, at) return math.abs(o.pos.x-at.x)+math.abs(o.pos.z-at.z)>10 end
p0.s.objects['terminal-1'].alive = false
p0.s.doors['atrium-door'].open = true
IATable.sync(st(), Workshop.tts(), p0)
assert(away(term, termAt), 'the destroyed terminal is off the map')
assert(away(door, doorAt), 'the open door is off the map')
p0.s.doors['atrium-door'].open = false
IATable.sync(st(), Workshop.tts(), p0)
assert(not away(door, doorAt) and math.abs(door.pos.x-doorAt.x)<0.01, 'the door shut again stands where it stood')
assert(away(term, termAt), 'a destroyed terminal stays off')
print('Imperial Assault mod map load tests passed')

-- When the mod's map doesn't line up, Buddy's own grid ----------------------------------------------------------------------
setUp({badMap=true})
eq(control('start').result, 'applied')
W.advance(MM.SETTLE+1)
call{op='public'}
assert(said('The mod\'s map didn\'t line up with Buddy\'s grid'), chat())
eq(st().play.layout, nil, 'Buddy\'s own layout')
assert(W.lines and #W.lines>50, 'Buddy draws its grid')
print('Imperial Assault mod map fallback tests passed')

-- Without the mod's setup on the table, as before: Buddy's own grid at once ----------------------------------------------------
fresh({})
call{op='seats', assign={Blue='person', Red='person'}}
eq(control('start').result, 'applied')
eq(#W.loadMaps, 0)
assert(W.lines and #W.lines>50, 'Buddy\'s grid straight away')
print('Imperial Assault mod map tests passed')

-- The Imperial Assault table agent and the mod's own figures (tts/imperial-assault/agent/modfigures.lua): on the mod's
-- map, each Imperial group comes from its deployment card through the mod's Spawn, one card at a time (two cards of one
-- name share the mod's data row), the heroes are the figures their sheets put out, and Buddy pushes health, strain,
-- conditions and activations from its own state to them. Buddy's own pawns when the mod's cards aren't there.
-- Run by src/run-lua.js with the agent bundle.
local bundle = arg and arg[1]
assert(bundle, 'pass the Imperial Assault agent bundle (src/run-lua.js does)')
dofile('test/fake-tts.lua')
dofile(bundle)
dofile('test/fake-imperial-assault.lua')
local J, A, MM, MF = Workshop.json, IAAgent, IAModMap, IAModFigures
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end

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
local function control(command)
  return call{op='control', requestId='c'..calls..'-'..command, command=command}
end
local function chat() local t = {} for i,s in ipairs(W.said) do t[i] = s.text end return table.concat(t, '\n') end
local function said(part) return string.find(chat(), part, 1, true)~=nil end
local function setUp(opts)
  opts.modSetup, opts.unused = 'done', false
  fresh(opts)
  call{op='seats', assign={Blue='person', Red='person'}}
  W.drag('Fenn Signis', 'Blue'); W.drag('Gaarkhan', 'Red')
  call{op='public'}
  W.press('Fenn Signis', 'Blue'); W.press('Gaarkhan', 'Red')
  for _=1,3 do call{op='public'} end
  eq(call{op='public'}.phase, 'seating', 'the setup is done')
  eq(control('start').result, 'applied')
  W.advance(MM.SETTLE+1)
end
local function piece(id) local g = st().pieces['figure:'..id]; return g and W.byGuid[g] end
local function imperialIds()
  local out = {}
  for _,gid in ipairs(st().play.s.groupOrder) do
    local g = st().play.s.groups[gid]
    if g.side=='imperial' then for _,id in ipairs(g.figures) do out[#out+1] = id end end
  end
  return out
end
local function sync() IATable.sync(st(), Workshop.tts(), st().play) end

-- The Empire's groups from their cards, one card at a time ------------------------------------------------------------------
setUp({})
for _=1,15 do call{op='public'} end
local black = {}
for _,s in ipairs(W.spawns) do if s.colour=='Black' then black[#black+1] = s end end
eq(#black, 3, 'Aftermath\'s three opening groups spawned through the mod, as Black')
for i,s in ipairs(black) do
  eq(s.reloaded, false, 'a real spawn, not the reload mode')
  eq(s.drawn, i, 'card '..i..' spawned before the next was drawn')
end
assert(said('The Empire\'s figures come from the mod\'s deployment cards'), chat())
local L, grid = st().play.layout, IAMap.maps.aftermath
for _,id in ipairs(imperialIds()) do
  local obj = piece(id)
  assert(obj and obj.description=='Current Map', id..' is the mod\'s own figure')
  local f = st().play.s.figures[id]
  local c = IATable.centre(L, grid, f.x, f.y, f.w, f.h)
  assert(math.abs(obj.pos.x-c.x)<0.01 and math.abs(obj.pos.z-c.z)<0.01, id..' stands on its square')
end
-- The heroes are the figures their sheets put out, so Buddy has no pawns at all on the mod's map.
local fenn = piece('fenn')
assert(fenn and fenn.description=='Token' and fenn.nickname=='Fenn Signis', 'Fenn is the figure from Fenn\'s sheet')
local pawns = 0 for _,o in ipairs(W.spawned) do if (o.type=='PlayerPawn' or o.type=='BlockSquare') and o.guid~=st().board then pawns = pawns+1 end end
eq(pawns, 0, 'no pawns or blocks of Buddy\'s')
-- A person's move is read from the mod's figure.
local f = st().play.s.figures.fenn
local to = IATable.centre(L, grid, f.x+1, f.y)
fenn.pos = {x=to.x, y=fenn.pos.y, z=to.z}
local x, y = IATable.readFigure(st(), Workshop.tts(), st().play, 'fenn')
eq(x, f.x+1, 'read from the hero\'s figure'); eq(y, f.y)
fenn.pos = {x=IATable.centre(L, grid, f.x, f.y).x, y=fenn.pos.y, z=IATable.centre(L, grid, f.x, f.y).z}
-- Once every group is out, a request reads nothing more than it did.
local scans = W.calls.scan
for _=1,3 do call{op='public'} end
eq(W.calls.scan, scans, 'no table scans once the figures are out')
print('Imperial Assault mod figures spawn tests passed')

-- Buddy's state pushed to the mod's figures --------------------------------------------------------------------------------
local trooperId = st().play.s.groups.stormtrooper.figures[1]
local trooper = piece(trooperId)
local tf = st().play.s.figures[trooperId]
local maxHealth = IATactics.stat(tf, 'health')
local drawn = trooper.script.refreshed
tf.damage = 2
sync()
eq(trooper.script.health.value, maxHealth-2, 'health pushed'); eq(trooper.script.health.max, maxHealth)
eq(trooper.script.refreshed, drawn+1, 'the bar redrawn once')
sync()
eq(trooper.script.refreshed, drawn+1, 'nothing pushed when nothing changed')
tf.conditions.stunned = true
sync()
eq(trooper.script.stats.Stunned, true, 'Stunned shown on the figure')
tf.conditions.stunned = nil
sync()
eq(trooper.script.stats.Stunned, false, 'and taken off again')
-- Activation: the group's icon in the mod's bars shows exhausted, then ready again.
local bar = string.match(trooper.script.prefix, '^(%u%d+)')
st().play.s.groups.stormtrooper.used = 1
sync()
eq(W.ui[bar..'_AT'].image, 'Activation_End', 'the group\'s activation icon')
st().play.s.groups.stormtrooper.used = 0
sync()
eq(W.ui[bar..'_AT'].image, 'Activation_Start', 'readied')
-- A defeated figure: health 0 through the mod, which takes the figure off; Buddy forgets it and destroys nothing itself.
local officerId = st().play.s.groups.officer.figures[1]
local officer = piece(officerId)
st().play.s.figures[officerId].alive = false
sync()
eq(officer.script.health.value, 0, 'health 0 pushed to the defeated figure')
eq(st().pieces['figure:'..officerId], nil, 'Buddy forgets a defeated figure')
-- A wounded hero: health 0 once, so the mod turns the sheet over, then Buddy's numbers.
local ff = st().play.s.figures.fenn
ff.wounded, ff.damage = true, 1
sync()
eq(W.wounds['Fenn Signis'], 1, 'the mod wounded Fenn')
eq(fenn.script.health.value, IATactics.stat(ff, 'health')-1, 'then Buddy\'s health for the wounded side')
sync()
eq(W.wounds['Fenn Signis'], 1, 'wounded once only')
print('Imperial Assault mod figures push tests passed')

-- Without the mod's deployment cards: Buddy's own pawns for the Empire ------------------------------------------------------
setUp({noDeployDeck=true})
for _=1,4 do call{op='public'} end
assert(said('Buddy can\'t find the mod\'s Imperial deployment cards, so it uses its own pawns for the Empire'), chat())
for _,id in ipairs(imperialIds()) do
  local obj = piece(id)
  assert(obj and obj.type=='PlayerPawn', id..' is a pawn of Buddy\'s')
end
eq(piece('fenn').description, 'Token', 'the heroes are still the mod\'s figures')
print('Imperial Assault mod figures fallback tests passed')

-- The next mission of a campaign (the overnight run's A Simple Task, a grey side mission) -------------------------------------
setUp({})
for _=1,15 do call{op='public'} end
eq(#W.loadMaps, 1, 'Aftermath on the mod\'s map')
dofile('tts/imperial-assault/maps/a-simple-task.lua')
dofile('tts/imperial-assault/missions/a-simple-task.lua')
-- Buddy dealt the side mission deck at setup; A Simple Task is in it.
local sideDeck = W.make{type='Deck', nickname='Side mission deck', description='Buddy: side mission deck', pos={x=62.5, y=1, z=-12.2},
  rot={x=0, y=0, z=180}, cards={801, 802, 803}, cardNames={'Friends of Old', 'A Simple Task', 'Viper\'s Den'}}
local spawnsBefore = #W.spawns
local ok, why = A.beginMission(st(), Workshop.tts(), 'a-simple-task', 2)
assert(ok, tostring(why))
eq(W.clears, 1, 'the mod\'s Clear Map took Aftermath\'s map, markers and Imperial figures off first')
assert(said('Buddy cleared Aftermath from the table with the mod\'s Clear Map'), chat())
eq(#W.loadMaps, 2, 'then the mod laid out the next map'); eq(W.loadMaps[2].name, 'A Simple Task'); eq(W.loadMaps[2].colour, 'Black')
eq(#sideDeck.cards, 2, 'from its card in Buddy\'s side mission deck')
W.advance(MM.SETTLE+1)
for _=1,15 do call{op='public'} end
assert(said('A Simple Task is on the mod\'s own map: 7 of 7 terminals and crates on their squares'), chat())
local newSpawns = 0
for i=spawnsBefore+1,#W.spawns do if W.spawns[i].colour=='Black' then newSpawns = newSpawns+1 end end
eq(newSpawns, 2, 'A Simple Task\'s two opening groups through the mod (the Stormtrooper card from Aftermath again, put back by Clear Map)')
local L2, grid2 = st().play.layout, IAMap.maps['a-simple-task']
for _,id in ipairs(imperialIds()) do
  local obj = piece(id)
  assert(obj and obj.description=='Current Map', id..' is the mod\'s own figure, one that exists now')
  local f = st().play.s.figures[id]
  local c = IATable.centre(L2, grid2, f.x, f.y, f.w, f.h)
  assert(math.abs(obj.pos.x-c.x)<0.01 and math.abs(obj.pos.z-c.z)<0.01, id..' stands on its square of the new map')
end
-- A hero's damage reaches its figure on the mod's map in the next mission too (the overnight run's Under Siege showed
-- the heroes' bars still full).
local fennNow = piece('fenn')
assert(fennNow and fennNow.description=='Token', 'Fenn is the figure from Fenn\'s sheet again')
local ffNext = st().play.s.figures.fenn
ffNext.damage = 2
sync()
eq(fennNow.script.health.value, IATactics.stat(ffNext, 'health')-2, 'Fenn\'s damage on the mod\'s figure')
eq(fennNow.script.health.max, IATactics.stat(ffNext, 'health'), 'and its maximum, Legendary included')
-- A push the mod's figure refuses is said once, not swallowed.
fennNow.setTable = function() error('no such table') end
ffNext.damage = 3
sync(); ffNext.damage = 4; sync()
local refused = 0 for _,s in ipairs(W.said) do if string.find(s.text, 'could not update Fenn Signis', 1, true) then refused = refused+1 end end
eq(refused, 1, 'said once')
print('Imperial Assault mod figures next mission tests passed')

-- A Buddy restarted mid-campaign doesn't remember the last mission's map, but the table shows it: cleared all the same.
setUp({})
for _=1,15 do call{op='public'} end
st().modMapOut = nil
W.make{type='Deck', nickname='Side mission deck', description='Buddy: side mission deck', pos={x=62.5, y=1, z=-12.2},
  rot={x=0, y=0, z=180}, cards={811, 812}, cardNames={'A Simple Task', 'Viper\'s Den'}}
assert(A.beginMission(st(), Workshop.tts(), 'a-simple-task', 2))
eq(W.clears, 1, 'what the mod laid out for a mission is still on the table, so Clear Map runs first')
assert(said('Buddy cleared the last mission from the table with the mod\'s Clear Map'), chat())
print('Imperial Assault mod figures restart tests passed')

-- A Buddy attaching to the table's own state mid-mission (the overnight run): A Simple Task is in play in the table's
-- Lua state, but the table still shows Aftermath's map. Before any turn Buddy clears it and lays out A Simple Task's.
setUp({})
for _=1,15 do call{op='public'} end
W.make{type='Deck', nickname='Side mission deck', description='Buddy: side mission deck', pos={x=62.5, y=1, z=-12.2},
  rot={x=0, y=0, z=180}, cards={821, 822}, cardNames={'A Simple Task', 'Viper\'s Den'}}
do
  -- The old Buddy began A Simple Task without its map (as the code before this did): Aftermath's stays out.
  local load, clear = LoadMap, clearmap
  LoadMap, clearmap = nil, function() end
  assert(A.beginMission(st(), Workshop.tts(), 'a-simple-task', 2))
  LoadMap, clearmap = load, clear
end
st().modMapOut = nil
local clearsBefore, loadsBefore = W.clears, #W.loadMaps
-- A new Buddy installs over that state.
IAAgent.reinstalled(st())
local resumed = call{op='public'}
eq(W.clears, clearsBefore+1, 'the wrong map is cleared first')
eq(#W.loadMaps, loadsBefore+1, 'then the mission\'s own map is laid out'); eq(W.loadMaps[#W.loadMaps].name, 'A Simple Task')
eq(#resumed.waitingFor, 0, 'no turn is taken meanwhile')
assert(said('Buddy carries on A Simple Task from the table\'s own state'), chat())
W.advance(MM.SETTLE+1)
for _=1,15 do call{op='public'} end
assert(said('A Simple Task is on the mod\'s own map'), chat())
assert(#call{op='public'}.waitingFor>0, 'then play goes on')
-- With the right map already out and checked, a reinstall changes nothing on the table.
clearsBefore, loadsBefore = W.clears, #W.loadMaps
IAAgent.reinstalled(st())
call{op='public'}
eq(W.clears, clearsBefore, 'nothing cleared'); eq(#W.loadMaps, loadsBefore, 'nothing loaded')
print('Imperial Assault mod figures resume tests passed')

-- A mission whose card can't be found says so, and Buddy draws its own grid.
setUp({})
for _=1,15 do call{op='public'} end
-- Its card in no deck on the table (the grey side mission deck the mod laid out had it).
for _,o in ipairs(W.objects) do
  for i=#(o.cardNames or {}),1,-1 do
    if o.cardNames[i]=='A Simple Task' then table.remove(o.cardNames, i); table.remove(o.cards, i); table.remove(o.cardGuids, i) end
  end
end
ok = A.beginMission(st(), Workshop.tts(), 'a-simple-task', 2)
assert(ok)
assert(said('Buddy can\'t find A Simple Task\'s mission card on the table, so it draws its own grid'), chat())
print('Imperial Assault mod figures tests passed')

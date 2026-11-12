-- Imperial Assault: the games master's play of a mission (tts/imperial-assault/agent/play.lua) on Aftermath. Pure
-- Lua; run with Fengari by src/run-lua.js.
for _,f in ipairs({'tts/imperial-assault/maps/map.lua', 'tts/imperial-assault/tactics/dice.lua', 'tts/imperial-assault/tactics/units.lua',
  'tts/imperial-assault/tactics/map.lua', 'tts/imperial-assault/tactics/sight.lua', 'tts/imperial-assault/tactics/rules.lua',
  'tts/imperial-assault/maps/aftermath.lua', 'tts/imperial-assault/missions/mission.lua', 'tts/imperial-assault/missions/aftermath.lua',
  'tts/imperial-assault/agent/play.lua'}) do dofile(f) end
local T, P = IATactics, IAPlay
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function has(text, part, label) assert(type(text)=='string' and string.find(text, part, 1, true), (label or 'text')..' should contain '..part..': '..tostring(text)) end
-- IATactics.check refuses its own Self-Destruct pause (a pending end-of-round choice with no figure active); that
-- one case is allowed here and reported to the tactics session.
local function check(st)
  local err = T.check(st)
  if err=='a choice is pending with no one active' and st.pending and st.pending.kind=='endOfRound' then return nil end
  return err
end
local function find(list, pred) for _,a in ipairs(list) do if pred(a) then return a end end end
local function any(news, part) for _,l in ipairs(news or {}) do if string.find(l, part, 1, true) then return true end end return false end

local function fresh(heroes, random)
  return P.new{mission=IAMissions.aftermath, heroes=heroes or {{unit='fenn', seat='Blue'}, {unit='gaarkhan', seat='Red'}}, random=random or math.random}
end
local function act(p, pred, label)
  local c = find(P.legal(p), pred)
  assert(c, 'no legal choice for '..(label or '?'))
  local ok, news = P.act(p, c)
  assert(ok, tostring(news))
  assert(check(p.s)==nil, check(p.s))
  return news
end
local function put(p, id, x, y) local f = p.s.figures[id]; f.x, f.y = x, y end

-- Setting up ---------------------------------------------------------------------------------------------------------
local p = fresh()
local s = p.s
eq(s.round, 1); eq(s.threat, 0); eq(s.threatLevel, 2); eq(s.turn, 'rebel')
eq(s.figures['stormtrooper-1'].x, 2); eq(s.figures['stormtrooper-1'].y, 4)
eq(s.figures['probeDroid-1'].x, 3); eq(s.figures['officer-1'].y, 7)
eq(s.figures.fenn.side, 'rebel'); eq(s.groups.fenn.activations, 2, 'two heroes activate twice')
assert(s.figures.fenn.x and s.figures.gaarkhan.x, 'heroes are on the map')
assert(math.abs(s.figures.fenn.x-3)+math.abs(s.figures.fenn.y-1)<=2, 'heroes start at the entrance')
for id in pairs(s.figures) do assert(not string.find(id, 'reserve', 1, true), 'reserved groups stay off the map') end
eq(#p.reserved, 3)
eq(P.chooser(p), 'rebel'); eq(P.chooserSeat(p), nil, 'any Rebel seat may start')
local seats = P.readySeats(p); eq(#seats, 2)
local three = fresh({{unit='fenn', seat='Blue'}, {unit='gaarkhan', seat='Red'}, {unit='diala', seat='Green'}})
eq(three.s.groups.fenn.activations, 1, 'three heroes activate once')
local o = p.objects['terminal-1']; eq(o.attackable.health, 4); eq(o.attackable.by, 'rebel')
eq(p.points.red.active, false); eq(p.points.green.active, true)
print('Imperial Assault play setup tests passed')

-- Labels ---------------------------------------------------------------------------------------------------------------
eq(P.label(p, {type='activate', group='fenn', figure='fenn'}), 'Activate Fenn Signis')
eq(P.figureName(p, 'stormtrooper-2'), 'Stormtrooper 2'); eq(P.figureName(p, 'officer-1'), 'Imperial Officer')
eq(P.objectName(p, 'atrium-door'), 'the Atrium door'); eq(P.objectName(p, 'terminal-3'), 'the terminal 3')

-- Doors locked to the Empire, open to the Rebels -----------------------------------------------------------------------
p = fresh(); s = p.s
s.turn = 'imperial'
put(p, 'officer-1', 6, 7)
act(p, function(c) return c.type=='activate' and c.figure=='officer-1' end, 'officer activates')
assert(not find(P.legal(p), function(c) return c.type=='interact' and c.target=='atrium-door' end), 'Imperial figures may not open the door')
assert(find(T.legal(s), function(c) return c.type=='interact' and c.target=='atrium-door' end), 'the tactics alone would let it')
p = fresh(); s = p.s
put(p, 'fenn', 6, 6)
act(p, function(c) return c.type=='activate' and c.figure=='fenn' end)
assert(find(P.legal(p), function(c) return c.type=='interact' and c.target=='atrium-door' end), 'a hero may open it')
-- Terminals are attacked, not used.
put(p, 'gaarkhan', 4, 6)
assert(not find(P.legal(p), function(c) return c.type=='interact' and string.find(c.target, 'terminal', 1, true) end), 'terminals are not used in Aftermath')
print('Imperial Assault play door tests passed')

-- Fortified and Lockdown --------------------------------------------------------------------------------------------------
local news = act(p, function(c) return c.type=='interact' and c.target=='atrium-door' end, 'open the door')
assert(any(news, 'opens the Atrium door'), 'the door opening is announced')
assert(any(news, 'reserves arrive'), 'Fortified is announced')
eq(p.fired[1], 'fortified')
eq(P.chooser(p), 'imperial', 'the Empire chooses where the E-Web goes')
eq(P.chooserSeat(p), 'Black')
local choice = P.legal(p)
eq(#choice, 2); has(choice[1].label, 'yellow 1'); has(choice[2].label, 'yellow 2')
assert(s.figures['stormtrooper-reserve-3-1'], 'the reserved Stormtroopers deployed')
assert(s.figures['officer-reserve-2-1'], 'the reserved Officer deployed')
local storage = IAMap.maps.aftermath.areas['storage-room']
local inStorage = {} for _,k in ipairs(storage) do inStorage[k] = true end
assert(inStorage[s.figures['stormtrooper-reserve-3-1'].x..','..s.figures['stormtrooper-reserve-3-1'].y], 'in the Storage Room')
news = act(p, function(c) return c.type=='decide' and c.option==2 end, 'yellow 2')
local eweb = s.figures['eweb-reserve-1-1']
assert(eweb, 'the E-Web deployed')
assert(math.abs(eweb.x-12)+math.abs(eweb.y-7)<=1, 'at yellow 2')
eq(eweb.conditions.focused, true, 'focused')
eq(P.chooser(p), 'rebel', 'back to Fenn')
-- The round ends: Lockdown asks the Empire.
local guard = 0
while not p.decisions[1] and guard<60 do
  guard = guard+1
  local list = P.legal(p)
  local pick = find(list, function(c) return c.type=='end' end) or find(list, function(c) return c.type=='activate' end) or list[1]
  assert(P.act(p, pick))
end
eq(p.decisions[1].kind, 'choose', 'Lockdown')
eq(p.fired[2], 'lockdown')
eq(#P.legal(p), 2)
act(p, function(c) return c.type=='decide' and c.option==2 end, 'reseal the door')
eq(s.doors['atrium-door'].open, false, 'the door shuts')
eq(p.points.red.active, true, 'the red point opens')
eq(p.objects['atrium-door'].attackable.health, 8)
eq(p.lockedFor.rebel['atrium-door'], true, 'Rebels can no longer open it')
-- The status phase decision may come next (threat rose); answer it.
while p.decisions[1] do act(p, function(c) return c.type=='decide' end, 'status') end
print('Imperial Assault play event tests passed')

-- Attacking terminals to the Rebel win --------------------------------------------------------------------------------------
-- A rigged die: every roll shows face 3 (blue: 4 accuracy 2 damage; green: 1 accuracy 2 damage; black: 1 block).
p = fresh(nil, function(n) return 3 end); s = p.s
for _,id in ipairs({'stormtrooper-1', 'stormtrooper-2', 'stormtrooper-3', 'probeDroid-1', 'officer-1'}) do T.harm(s, s.figures[id], 99, 'test') end
p.seen = #s.log
put(p, 'fenn', 4, 6); put(p, 'gaarkhan', 5, 6)
act(p, function(c) return c.type=='activate' and c.figure=='fenn' end)
local hit = find(P.legal(p), function(c) return c.type=='attackObject' and c.target=='terminal-3' end)
assert(hit, 'Fenn may attack the terminal at 3,7')
eq(P.label(p, hit), 'Fenn Signis attacks the terminal 3')
news = act(p, function(c) return c.key==hit.key end)
assert(any(news, 'Result: 3 damage'), table.concat(news, ' | '))
assert(any(news, 'Defence: no dice, 1 fixed block'), table.concat(news, ' | '))
assert(any(news, '1 health left'), table.concat(news, ' | '))
eq(p.objects['terminal-3'].damage, 3)
news = act(p, function(c) return c.type=='attackObject' and c.target=='terminal-3' end, 'a hero may attack twice')
assert(any(news, 'is destroyed'), table.concat(news, ' | '))
eq(p.objects['terminal-3'].destroyed, true)
assert(not find(P.legal(p), function(c) return c.type=='attackObject' end), 'no actions left')
-- Next to an Imperial figure a terminal blocks one more.
local q = fresh(nil, function(n) return 3 end)
put(q, 'fenn', 4, 6); put(q, 'probeDroid-1', 2, 6)
act(q, function(c) return c.type=='activate' and c.figure=='fenn' end)
news = act(q, function(c) return c.type=='attackObject' and c.target=='terminal-3' end)
assert(any(news, '+1 block'), table.concat(news, ' | '))
assert(any(news, 'Result: 2 damage'), table.concat(news, ' | '))
-- The other three, then the win.
for _,t in ipairs({'terminal-1', 'terminal-2', 'terminal-4'}) do p.objects[t].damage = 3 end
local f = s.figures.gaarkhan
s.active = nil; s.turn = 'rebel'
put(p, 'gaarkhan', 7, 3)
act(p, function(c) return c.type=='activate' and c.figure=='gaarkhan' end)
act(p, function(c) return c.type=='attackObject' and c.target=='terminal-1' end, 'Gaarkhan next to terminal 1')
assert(p.objects['terminal-1'].destroyed)
-- The Storage Room's shelf stands between 7,3 and terminal 2, so he steps round it to 5,4 first.
put(p, 'gaarkhan', 5, 4)
act(p, function(c) return c.type=='attackObject' and c.target=='terminal-2' end, 'Gaarkhan next to terminal 2')
p.objects['terminal-4'].destroyed = true
local final = P.fact(p, {on='destroyed', object='terminal-4'})
eq(p.over.winner, 'rebel'); eq(p.over.id, 'terminals-destroyed')
assert(any(final, 'the Rebels win'), table.concat(final, ' | '))
eq(p.result.winner, 'rebel')
local card = find(p.result.effects, function(e) return e.kind=='missionCard' end)
eq(card.card, 'A New Threat')
assert(find(p.result.effects, function(e) return e.kind=='xp' end), 'the rewards for either side go with it')
eq(#P.legal(p), 0, 'nothing to choose once it is over')
print('Imperial Assault play terminal tests passed')

-- The Empire wins: every hero wounded, or round 6 over ---------------------------------------------------------------------
p = fresh(); s = p.s
T.harm(s, s.figures.fenn, 12, 'test')
act(p, function(c) return c.type=='activate' and c.figure=='gaarkhan' end)
T.harm(s, s.figures.gaarkhan, 14, 'test')
act(p, function(c) return c.type=='end' end)
eq(p.over and p.over.winner, 'imperial', 'every hero wounded'); eq(p.over.id, 'outlasted')
-- Round 6, by ending every activation.
p = fresh(); s = p.s
guard = 0
while not p.over and guard<2000 do
  guard = guard+1
  local list = P.legal(p)
  local pick = find(list, function(c) return c.type=='decide' and c.option==#list end) or find(list, function(c) return c.type=='end' end)
    or find(list, function(c) return c.type=='activate' end) or list[1]
  assert(P.act(p, pick))
end
eq(p.over.winner, 'imperial'); eq(p.result.round, 6)
eq(s.round, 7, 'the tactics went on to round 7')
print('Imperial Assault play ending tests passed')

-- Reinforcing in the status phase -------------------------------------------------------------------------------------------
p = fresh(); s = p.s
s.threat = 5
T.harm(s, s.figures['stormtrooper-2'], 3, 'test')
p.seen = #s.log
guard = 0
while not p.decisions[1] and guard<60 do
  guard = guard+1
  local list = P.legal(p)
  assert(P.act(p, find(list, function(c) return c.type=='end' end) or find(list, function(c) return c.type=='activate' end) or list[1]))
end
eq(p.decisions[1].kind, 'status')
eq(s.threat, 7, 'threat rose by 2 first')
local r = find(P.legal(p), function(c) return string.find(c.label, 'Reinforce Stormtrooper at the green point', 1, true) end)
assert(r, 'a reinforcement is offered')
news = act(p, function(c) return c.key==r.key end)
eq(s.figures['stormtrooper-2'].alive, true); eq(s.threat, 5)
assert(any(news, 'is reinforced'), table.concat(news, ' | '))
eq(#p.decisions, 0, 'nothing left to reinforce, so no more questions')
print('Imperial Assault play reinforcement tests passed')

-- Seeded random plays to the end, checked after every choice ----------------------------------------------------------------
local endings = {}
for seed=1,6 do
  math.randomseed(seed)
  local q = fresh(seed%3==0 and {{unit='fenn', seat='Blue'}, {unit='gaarkhan', seat='Red'}, {unit='diala', seat='Green'}} or nil, math.random)
  local steps = 0
  while not q.over and steps<3000 do
    steps = steps+1
    local list = P.legal(q)
    assert(#list>0, 'seed '..seed..': nothing to choose at step '..steps)
    -- Rebels go for terminals and the door when they can; otherwise anything.
    local pick = find(list, function(c) return c.type=='attackObject' end) or find(list, function(c) return c.type=='interact' end)
    if not pick or math.random(3)==1 then pick = list[math.random(#list)] end
    local ok, why = P.act(q, pick)
    assert(ok, 'seed '..seed..': '..tostring(why))
    local err = check(q.s)
    assert(err==nil, 'seed '..seed..': '..tostring(err))
  end
  assert(q.over, 'seed '..seed..' never ended')
  endings[q.over.id] = (endings[q.over.id] or 0)+1
end
assert(endings.outlasted, 'some plays end with the Empire winning')
print('6 seeded Aftermath plays passed')
print('Imperial Assault play tests passed')

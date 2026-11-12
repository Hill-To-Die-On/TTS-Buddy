-- Imperial Assault tactics on Aftermath's real grid (tts/imperial-assault/maps/aftermath.lua): blocking edges, the
-- two-square door as the only way indoors, attacking objects, and seeded playthroughs of the mission
-- (tts/imperial-assault/missions/aftermath.lua) with random legal choices, to an ending its tracker declares.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/aftermath.lua')
dofile('tts/imperial-assault/missions/mission.lua')
dofile('tts/imperial-assault/missions/aftermath.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local GRID = IAMap.maps.aftermath
local MISSION = IAMissions.aftermath
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function yes(v,label) if not v then error((label or 'check')..' should hold', 2) end end
local function no(v,label) if v then error((label or 'check')..' should not hold', 2) end end
local function must(ok, why) if not ok then error('refused: '..tostring(why), 2) end end
local function find(opts, typ, field, value) for _,o in ipairs(opts) do if o.type==typ and (field==nil or o[field]==value) then return o end end end
local function script(list) local i = 0 return function(n) i = i+1; local v = list[i]; assert(v, 'script ran out'); assert(v<=n); return v end end
local function last(s, kind) for i=#s.log,1,-1 do if s.log[i].event==kind then return s.log[i] end end end
local function unit(o) o = o or {}
  return {name='Unit', health=o.health or 10, speed=o.speed or 4, defence=o.defence or {'white'}, keywords=o.keywords,
    attack=o.attack or {type='ranged', dice={'blue'}, surges={}}, hero=o.hero, endurance=o.endurance}
end
local function fig(id, side, x, y, u) return {id=id, side=side, at={x,y}, unit=u or unit()} end
local function game(figures, o) o = o or {}; o.map = GRID; o.figures = figures; return T.new(o) end
local function activate(s, id) must(T.act(s, {type='activate', group=s.figures[id].group, figure=id})) end

-- Blocking edges (Blocking Terrain: blocking terrain on one edge of a space): the Storage Room's shelf runs along the
-- south of 6,3 and 7,3 and the east of 6,4, round terminal-2 -------------------------------------------------------
do
  local s = game({fig('a','rebel',6,3), fig('e','imperial',12,6)})
  eq(T.reach(s, 'a', 1)['6,4'], nil, 'not straight through the shelf')
  eq(T.reach(s, 'a', 2)['6,4'].cost, 2, 'round its west end, diagonally past the end of the shelf')
  eq(T.reach(s, 'a', 1)['7,4'], nil, 'nor through it diagonally, where its edges meet at 6,3')
  eq(T.adjacent(game({fig('a','rebel',6,3), fig('b','imperial',6,4)}), 'a', 'b'), false, 'squares either side of it are not adjacent')
  eq(T.distance(game({fig('a','rebel',6,3), fig('b','imperial',6,4)}), 'a', 'b'), 2, 'spaces are counted round it')
  eq(T.sight(game({fig('a','rebel',7,2), fig('b','imperial',7,5)}), 'a', 'b'), false, 'it blocks this sight line down the room')
  eq(T.sight(game({fig('a','rebel',8,2), fig('b','imperial',8,5)}), 'a', 'b'), true, 'one column east, past its end, the room is open')
  local mobile = game({fig('p','imperial',6,3,unit{keywords={mobile=true}}), fig('h','rebel',1,1)}, {initiative='imperial'})
  eq(T.reach(mobile, 'p', 1)['6,4'].cost, 1, 'a Mobile figure crosses a blocking edge (Blocking Terrain)')
end
do -- the Atrium door, two squares wide, is the only way indoors from the jungle
  local s = game({fig('h','rebel',3,1), fig('e','imperial',12,6)})
  local r = T.reach(s, 'h', 99)
  for k in pairs(r) do
    local x, y = T.parsePos(k)
    local indoors = (x>=5 and y<=5) or x>=7
    no(indoors, 'with the door closed, '..k..' is out of reach')
  end
  yes(r['6,6'] and r['6,7'], 'both doorway squares on the jungle side')
  s.doors['atrium-door'].open = true
  r = T.reach(s, 'h', 99)
  yes(r['7,6'] and r['10,8'] and r['6,2'], 'open, the corridor, the Atrium and the Storage Room beyond it')
end

do -- a door locked to one side only (the mission's rule that Imperial figures cannot open doors)
  local s = game({fig('h','rebel',6,6), fig('e','imperial',6,7)}, {allow={['atrium-door']={imperial=false}}})
  activate(s, 'h')
  yes(find(T.legal(s), 'interact', 'target', 'atrium-door'), 'a hero may still open it')
  local i = game({fig('h','rebel',1,1), fig('e','imperial',6,7)}, {initiative='imperial', allow={['atrium-door']={imperial=false}}})
  activate(i, 'e')
  eq(find(T.legal(i), 'interact', 'target', 'atrium-door'), nil, 'an Imperial figure may not')
end

-- Attacking objects (Attacking Objects) --------------------------------------------------------------------------
do -- a terminal with 4 health and a black die, 1 more block while an Imperial figure is next to it
  local s = game({fig('h','rebel',2,7,unit{attack={type='ranged', dice={'red','blue'}, surges={}}}), fig('e','imperial',12,6)})
  T.addObject(s, {id='terminal-3', kind='terminal', at={3,7}, health=4, defence={'black'}, by='rebel', blockBeside={side='imperial', amount=1}})
  activate(s, 'h')
  yes(find(T.legal(s), 'attack', 'target', 'terminal-3'), 'Rebels may attack it')
  must(T.act(s, {type='attack', target='terminal-3'}, {random=script({3, 4, 6})})) -- red 3, blue 4: 5 damage; black 6: block 1
  eq(s.objects['terminal-3'].alive, false); eq(last(s, 'destroyed').object, 'terminal-3')
  local b = game({fig('h','rebel',2,6,unit{attack={type='melee', dice={'red'}, surges={}}}), fig('e','imperial',4,6)}, {initiative='rebel'})
  T.addObject(b, {id='terminal-3', kind='terminal', at={3,7}, health=4, defence={'black'}, by='rebel', blockBeside={side='imperial', amount=1}})
  activate(b, 'h'); must(T.act(b, {type='attack', target='terminal-3'}, {random=script({3, 3})})) -- red 3; black 3: block 1
  eq(last(b, 'attack').block, 2, 'one rolled and one for the stormtrooper beside it'); eq(b.objects['terminal-3'].damage, 1)
  local i = game({fig('h','rebel',12,6), fig('e','imperial',2,7)}, {initiative='imperial'})
  T.addObject(i, {id='terminal-3', kind='terminal', at={3,7}, health=4, defence={'black'}, by='rebel'})
  activate(i, 'e'); eq(find(T.legal(i), 'attack', 'target', 'terminal-3'), nil, 'Imperial figures may not')
end
do -- an attackable door occupies the empty squares sharing an edge with it; destroying it opens it
  local s = game({fig('h','rebel',6,6,unit{attack={type='melee', dice={'red','red'}, surges={}}}), fig('e','imperial',12,6)})
  T.addObject(s, {id='atrium-door', kind='door', door='atrium-door', health=8, defence={'black'}, by='rebel'})
  activate(s, 'h')
  yes(find(T.legal(s), 'attack', 'target', 'atrium-door'), 'from a doorway square')
  s.objects['atrium-door'].damage = 6
  must(T.act(s, {type='attack', target='atrium-door', space=find(T.legal(s), 'attack', 'target', 'atrium-door').space}, {random=script({3, 3, 6})}))
  eq(s.doors['atrium-door'].open, true, 'destroyed: open'); eq(last(s, 'doorOpened').door, 'atrium-door')
end

-- Seeded playthroughs ----------------------------------------------------------------------------------------------
local function generator(seed)
  local x = seed % 2147483646 + 1
  return function(n) x = (x*16807) % 2147483647; return x % n + 1 end
end
local function pick(list, random) return list[random(#list)] end
local function xy(at) local x, y = at:match('^(%d+),(%d+)$'); return tonumber(x), tonumber(y) end

-- Set the mission up in the engine from its own data: heroes nearest the entrance, initial groups where the map shows
-- them, terminals attackable by the Rebels, doors locked to Imperial figures.
local function setup(seed)
  local m = MISSION
  local s = T.new{map=GRID, mode='campaign', threat=m.setup.threat, threatLevel=m.setup.threatLevel, round=m.setup.round, figures={}}
  local ex, ey = xy('3,1')
  for _,id in ipairs({'fenn', 'gaarkhan', 'diala'}) do
    assert(T.deploy(s, {id=id, unit=id, side='rebel', at={ex, ey}, figures={id}, ready=true}))
  end
  for _,unitId in ipairs(m.setup.initial) do
    local figures = {}
    for i,at in ipairs(m.setup.positions[unitId]) do local x, y = xy(at); figures[i] = {id=unitId..'-'..i, at={x, y}} end
    T.addGroup(s, {id=unitId, side='imperial', unit=unitId, figures=figures})
  end
  for _,rule in ipairs(m.rules) do
    if rule.allow then for k,v in pairs(rule.allow) do s.allow[k] = rule.side and {[rule.side]=v} or v end end
    if rule.id=='attack-terminals' then
      for _,o in ipairs(m.map.objects) do
        if o.kind=='terminal' then
          local x, y = xy(o.at)
          T.addObject(s, {id=o.id, kind='terminal', at={x, y}, health=rule.health, defence=rule.defence, by='rebel', blockBeside={side='imperial', amount=rule.blockNextToImperial}})
        end
      end
    end
  end
  assert(T.check(s)==nil)
  return s
end

-- Carry out what the tracker says the mission does.
local function carryOut(s, effects, random)
  for _,e in ipairs(effects) do
    if e.kind=='deploy' then
      local where
      if e.to.points then where = T.point(s, pick(e.to.points, random))
      elseif e.to.area then local x, y = xy(GRID.areas[e.to.area][1]); where = {x=x, y=y} end
      local g = T.deploy(s, {id='reserve-'..e.group, unit=e.group, at={where.x, where.y}})
      if g and e.focused then for _,id in ipairs(g.figures) do s.figures[id].conditions.focused = true end end
    elseif e.kind=='choose' then
      carryOut(s, pick(e.options, random).effects, random)
    elseif e.kind=='setHealth' then
      for _,o in pairs(s.objects) do if o.kind==e.target and o.alive then o.unit.health = e.health end end
    elseif e.kind=='closeDoor' then
      s.doors[e.door].open = false
      if e.locked then s.allow[e.door] = false end
    elseif e.kind=='attackable' then
      T.addObject(s, {id=e.target, kind='door', door=e.target, health=e.health, defence=e.defence, by=e.by})
    end
  end
end

-- Players, choosing only from the legal list. Rebels head for the nearest terminal standing, open the Atrium door only
-- once no terminal can be reached without it, attack terminals when they can and rest when close to being wounded;
-- the Empire heads for the nearest hero and attacks when it can. Both fall back to random choices now and then.
-- Ten seeds; with the engine and heroes as they stand, seed 9 is a Rebel win and the rest Imperial ones.
-- How many legal steps each square is from the nearest goal (walls, closed doors and terrain as for movement,
-- figures ignored). Rebel goals: every object standing (terminals, and the door once it can be attacked), with
-- withDoors the closed doors' squares as well while the Rebels may open them; Imperial goals: the heroes.
local function goals(s, side, withDoors)
  local out = {}
  if side=='rebel' then
    for _,o in pairs(s.objects) do
      if o.alive then for _,sq in ipairs(T.squaresOf(o)) do out[#out+1] = sq end end
    end
    for id,d in pairs(withDoors and s.doors or {}) do
      local rule = s.allow[id]
      if type(rule)=='table' then rule = rule.rebel end
      if not d.open and rule~=false then
        for k in pairs(s.map.doors[id].squares) do local x, y = T.parsePos(k); out[#out+1] = {x, y} end
      end
    end
  else
    for _,id in ipairs(s.order) do local f = s.figures[id]; if f.alive and f.side=='rebel' then out[#out+1] = {f.x, f.y} end end
  end
  return out
end
local function field(s, side, withDoors)
  local dist, queue, head = {}, {}, 1
  for _,g in ipairs(goals(s, side, withDoors)) do local k = T.key(g[1], g[2]); if dist[k]==nil then dist[k] = 0; queue[#queue+1] = g end end
  while head<=#queue do
    local sq = queue[head]; head = head+1
    local d = dist[T.key(sq[1], sq[2])]
    for _,dir in ipairs(T.DIRECTIONS) do
      local nx, ny = sq[1]+dir[1], sq[2]+dir[2]
      local nk = T.key(nx, ny)
      local here = s.map.squares[nk]
      if dist[nk]==nil and here and here.terrain~='blocking' and here.terrain~='impassable' and T.canStep(s, nx, ny, -dir[1], -dir[2], 'move') then
        dist[nk] = d+1; queue[#queue+1] = {nx, ny}
      end
    end
  end
  return dist
end
-- The Rebels' field: the terminals while any hero can reach one, the door as well once none can.
local function rebelField(s)
  local dist = field(s, 'rebel', false)
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if f.alive and f.side=='rebel' and dist[T.key(f.x, f.y)] then return dist, false end
  end
  return field(s, 'rebel', true), true
end
local function towards(s, list, side)
  local dist = side=='rebel' and rebelField(s) or field(s, side)
  local best, bestD = {}, math.huge
  for _,o in ipairs(list) do
    local x, y = T.parsePos(o.to)
    local d = dist[T.key(x, y)] or math.huge
    if d<bestD then best, bestD = {o}, d elseif d==bestD then best[#best+1] = o end
  end
  return best
end
-- In tenths, how often each side picks at random: the Empire's focused fire wears every hero down by round 6 if it
-- never errs, so it errs often enough for the heroes to win some games.
local REBEL_RANDOM, IMPERIAL_RANDOM = 1, 4
local function choose(s, opts, random)
  local side = T.chooser(s)
  local byType, kinds = {}, {}
  for _,o in ipairs(opts) do
    if not byType[o.type] then byType[o.type] = {}; kinds[#kinds+1] = o.type end
    table.insert(byType[o.type], o)
  end
  if random(10)<=(side=='rebel' and REBEL_RANDOM or IMPERIAL_RANDOM) then return pick(byType[pick(kinds, random)], random) end
  if side=='rebel' then
    -- The heroes play for the terminals: hit one when they can, open the door when they must, rest when badly hurt,
    -- close in, and fight the garrison only when that gets them no nearer.
    if byType.attack then
      local objects = {}
      for _,o in ipairs(byType.attack) do if s.objects[o.target] then objects[#objects+1] = o end end
      if #objects>0 then return pick(objects, random) end
    end
    local dist, needDoor = rebelField(s)
    if byType.interact and needDoor then
      for _,o in ipairs(byType.interact) do if s.doors[o.target] then return o end end
    end
    local a = s.active
    local f = a and a.figure and s.figures[a.figure]
    if byType.rest and f and f.damage>=f.unit.health-4 then return byType.rest[1] end
    local moves = byType.move or byType.spend
    if moves and f then
      local here = dist[T.key(f.x, f.y)] or math.huge
      local best = towards(s, moves, side)
      local x, y = T.parsePos(best[1].to)
      if (dist[T.key(x, y)] or math.huge)<here then return pick(best, random) end
    end
    if byType.attack then return pick(byType.attack, random) end
    if moves then return pick(towards(s, moves, side), random) end
  else
    if byType.attack then return pick(byType.attack, random) end
    local moves = byType.move or byType.spend
    if moves then return pick(towards(s, moves, side), random) end
  end
  return pick(byType[pick(kinds, random)], random)
end

local function play(seed)
  local random = generator(seed)
  local s = setup(seed)
  local ms = IAMission.new(MISSION)
  local seen, ending, heroesReported = 0, nil, false
  local function hear(fact)
    local out = IAMission.notify(ms, fact)
    for _,ev in ipairs(out.events) do carryOut(s, ev.effects, random) end
    if out.ending and not ending then ending = out.ending; ending.round = fact.round end
  end
  local steps = 0
  while not ending do
    local opts = T.legal(s)
    assert(#opts>0, 'seed '..seed..': no choice in round '..s.round)
    local choice = choose(s, opts, random)
    local ok, why = T.act(s, choice, {random=random, endOfRound=function(st)
      -- the Imperial player reinforces where it can, at the green point
      for _,gid in ipairs(st.groupOrder) do
        if st.groups[gid].side=='imperial' then T.reinforce(st, gid, {point='green', pay=true}) end
      end
    end})
    assert(ok, 'seed '..seed..': a legal choice was refused: '..choice.key..' ('..tostring(why)..')')
    local err = T.check(s)
    assert(err==nil, 'seed '..seed..' after '..choice.key..': '..tostring(err))
    for i=seen+1,#s.log do
      local e = s.log[i]
      if e.event=='doorOpened' then hear({on='doorOpened', door=e.door, round=s.round})
      elseif e.event=='destroyed' then hear({on='destroyed', object=e.object, kind=e.kind, round=s.round})
      elseif e.event=='roundEnd' then hear({on='endOfRound', round=e.round}) end
      if ending then break end
    end
    seen = #s.log
    if not ending and not heroesReported and T.heroesDown(s) then heroesReported = true; hear({on='heroesWounded', round=s.round}) end
    steps = steps+1
    assert(steps<5000, 'seed '..seed..': the mission never ends')
  end
  return ending, s
end

local winners, lines = {}, {}
for seed=1,10 do
  local ending, s = play(seed)
  winners[ending.winner] = (winners[ending.winner] or 0)+1
  local destroyed = 0
  for _,o in pairs(s.objects) do if o.kind=='terminal' and not o.alive then destroyed = destroyed+1 end end
  lines[#lines+1] = 'seed '..seed..': '..ending.id..' ('..ending.winner..') in round '..ending.round..', '..destroyed..' terminals destroyed'
end
for _,l in ipairs(lines) do print(l) end
yes(winners.rebel and winners.rebel>0, 'some playthrough ends in a Rebel win')
yes(winners.imperial and winners.imperial>0, 'some playthrough ends in an Imperial win')

print('Imperial Assault Aftermath tests passed')

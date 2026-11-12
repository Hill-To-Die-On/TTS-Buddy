-- Imperial Assault map grids (tts/imperial-assault/maps/): the format's checks catch bad maps, and every map in the
-- folder loads, with every square reachable from the entrance as the map says.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/training-yard.lua')
local M = IAMap
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function problems(def) return M.validate(def) end
local function mentions(list, part)
  for _,p in ipairs(list) do if string.find(p, part, 1, true) then return true end end
  return false
end
local function base(extra)
  local def = {id='tiny', how='test', sure='high', trust='drafted', rows={'...', '.b.', '...'}, points={{kind='entrance', at='1,1'}}}
  for k,v in pairs(extra or {}) do def[k] = v end
  return def
end

-- The format's checks.
eq(#problems(base()), 0, 'a sound map has no problems')
assert(mentions(problems(base{rows={'...', '..', '...'}}), 'row 2'), 'rows of different lengths')
assert(mentions(problems(base{rows={'...', '.q.', '...'}}), 'unknown square'), 'unknown characters')
assert(mentions(problems(base{walls={'1,1 E', '2,1 W'}}), 'already listed'), 'the same wall twice')
assert(mentions(problems(base{walls={'3,1 E'}}), 'map edge'), 'a wall on the map edge')
assert(mentions(problems(base{walls={'1,1'}}), 'x,y side'), 'a badly written wall')
assert(mentions(problems(base{doors={{id='d', at='1,1 E'}, {id='d', at='1,2 E'}}}), 'used twice'), 'door ids are unique')
assert(mentions(problems(base{points={{kind='entrance', at='2,2'}}}), 'blocking'), 'a point on blocking terrain')
assert(mentions(problems(base{points={{kind='entrance', at='1,1'}, {kind='crate', at='9,9'}}}), 'off the map'), 'a point off the map')
assert(mentions(problems(base{points={{kind='entrance', at='1,1'}, {kind='lamp', at='3,3'}}}), 'unknown kind'), 'unknown point kinds')
assert(mentions(problems(base{points={}}), 'no entrance'), 'a map needs an entrance')
-- A square walled off from the entrance is caught; a door counts as a way through.
local boxed = base{rows={'.....', '.....', '.....'}, walls={'4,1 E', '4,2 E'}} -- a wall run with a gap at the end
eq(#problems(boxed), 0)
local sealed = base{rows={'..#..', '..#..', '..#..'}}
assert(mentions(problems(sealed), 'cannot be reached'), 'squares cut off by solid ground')
local doored = base{rows={'..#..', '.....', '..#..'}, walls={}, doors={{id='gate', at='2,2 E'}}}
eq(#problems(doored), 0, 'a door joins the halves')
local m = M.load(doored)
eq(M.edge(m, 2, 2, 3, 2), 'door:gate'); eq(M.edge(m, 3, 2, 2, 2), 'door:gate', 'either way round')
eq(M.reachable(m, 1, 1)['5,1'], nil, 'with the door shut the far side is out of reach')
assert(M.reachable(m, 1, 1, {open={gate=true}})['5,1'], 'and in reach once it opens')
local ok = pcall(M.load, sealed); assert(not ok, 'a map with problems is not loaded')
-- Impassable edges (the Learn to Play: a dotted red border between spaces; no movement across it, but the squares stay
-- adjacent and sight passes) and doors wider than one square.
assert(mentions(problems(base{impassable={'3,1 E'}}), 'map edge'), 'an impassable edge on the map edge')
assert(mentions(problems(base{walls={'1,1 E'}, impassable={'2,1 W'}}), 'already listed'), 'an edge is a wall or impassable, not both')
local railed = base{rows={'.....', '.....', '.....'}, impassable={'2,1 E', '2,2 E'}}
eq(#problems(railed), 0, 'a railing with a gap')
local rm = M.load(railed)
eq(M.edge(rm, 2, 1, 3, 1), 'impassable'); eq(M.edge(rm, 3, 2, 2, 2), 'impassable', 'either way round')
eq(M.edge(rm, 2, 3, 3, 3), nil, 'the gap is open')
local fenced = base{rows={'.....', '.....', '.....'}, impassable={'2,1 E', '2,2 E', '2,3 E'}}
assert(mentions(problems(fenced), 'cannot be reached'), 'impassable edges stop movement, so they can cut a map in two')
local wide = base{rows={'.....', '.....', '.....'}, walls={'2,1 E'}, doors={{id='gate', at={'2,2 E', '2,3 E'}}}}
eq(#problems(wide), 0, 'a door two squares wide')
local wm = M.load(wide)
eq(M.edge(wm, 2, 2, 3, 2), 'door:gate'); eq(M.edge(wm, 2, 3, 3, 3), 'door:gate', 'both edges are the one door')
eq(M.reachable(wm, 1, 1)['5,1'], nil, 'shut'); assert(M.reachable(wm, 1, 1, {open={gate=true}})['5,1'], 'open')
eq(#wm.doors.gate.edges, 2, 'the door knows both its edges')
assert(mentions(problems(base{doors={{id='g', at={}}}}), 'door g'), 'a wide door needs at least one edge')
print('Imperial Assault map format tests passed')

-- Every map in the folder.
local count = 0
for id,def in pairs(M.maps) do
  count = count+1
  local list = problems(def)
  assert(#list==0, id..': '..tostring(list[1]))
  local map = M.load(def)
  local entrance = M.pointsOf(map, 'entrance')[1]
  local reach = M.reachable(map, entrance.x, entrance.y, {doorsOpen=true})
  for y=1,map.h do for x=1,map.w do
    if M.ENTER[M.square(map, x, y) or ''] then assert(reach[x..','..y], id..': '..x..','..y..' reachable') end
  end end
end
assert(count>=1, 'at least the training yard')

-- The training yard's own facts, which the tactics tests lean on.
local yard = M.load(M.maps['training-yard'])
eq(yard.w, 12); eq(yard.h, 8)
eq(M.square(yard, 6, 3), 'blocking'); eq(M.square(yard, 10, 4), 'difficult'); eq(M.square(yard, 5, 6), 'impassable'); eq(M.square(yard, 1, 1), nil)
eq(M.edge(yard, 3, 4, 4, 4), 'wall'); eq(M.edge(yard, 5, 2, 5, 3), 'door:door-north'); eq(M.edge(yard, 6, 2, 6, 3), 'wall'); eq(M.edge(yard, 1, 3, 1, 2), 'edge')
eq(#M.pointsOf(yard, 'deployment'), 4); eq(#M.pointsOf(yard, 'terminal'), 2)
eq(M.reachable(yard, 1, 4)['7,1'], nil, 'the north room is behind a door')
print('Imperial Assault map grid tests passed')

-- Aftermath's placement data (not yet a grid): every piece sits on the square grid it claims.
dofile('tts/imperial-assault/maps/aftermath-placement.lua')
local A = IAMapPlacement.aftermath
assert(A and #A.tiles>0 and #A.markers>0, 'Aftermath placement data loads')
local function nearHalf(v) return math.abs(v*2-math.floor(v*2+0.5))<0.15 end
for _,t in ipairs(A.tiles) do assert(nearHalf(t.x) and nearHalf(t.z), t.name..' sits on the square grid') end
local terminals, doors, crates = 0, 0, 0
for _,mk in ipairs(A.markers) do
  if string.find(mk.name, 'Terminal', 1, true) then terminals = terminals+1 end
  if mk.name=='Door' then doors = doors+1 end
  if mk.name=='Crate' then crates = crates+1 end
end
eq(terminals, 3, 'three terminals'); eq(doors, 1, 'one door'); eq(crates, 3, 'three crates')
eq(M.maps.aftermath, nil, 'no Aftermath grid until the tile footprints are known')
print('Imperial Assault Aftermath placement tests passed')

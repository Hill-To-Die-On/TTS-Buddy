-- Imperial Assault map grids (tts/imperial-assault/maps/): the format's checks catch bad maps, and every map in the
-- folder loads, with every square reachable from the entrance as the map says.
dofile('tts/imperial-assault/maps/map.lua')
dofile('tts/imperial-assault/maps/training-yard.lua')
dofile('tts/imperial-assault/maps/aftermath.lua')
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
eq(#problems(base{points={}, reachFrom='3,3'}), 0, 'or a square to walk from when the heroes deploy anywhere')
assert(mentions(problems(base{points={}, reachFrom='2,2'}), 'reachFrom'), 'which must be enterable')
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
-- Blocking edges (the Rules Reference: blocking terrain on only one edge of a space, a solid red line) and named areas.
local shelved = base{rows={'....', '....', '....'}, blocked={'2,1 S', '2,2 E'}}
eq(#problems(shelved), 0, 'a shelf along two edges')
local sm = M.load(shelved)
eq(M.edge(sm, 2, 1, 2, 2), 'blocked'); eq(M.edge(sm, 3, 2, 2, 2), 'blocked', 'either way round')
local cut = base{rows={'...', '...'}, blocked={'1,1 S', '2,1 S', '3,1 S'}}
assert(mentions(problems(cut), 'cannot be reached'), 'blocking edges stop the walk')
assert(not M.reachable(M.load(cut, true), 1, 1)['1,2'], 'so the far row is out of reach')
assert(mentions(problems(base{walls={'1,1 E'}, blocked={'2,1 W'}}), 'already listed'), 'an edge is a wall or blocked, not both')
assert(mentions(problems(base{blocked={'3,3 S'}}), 'map edge'), 'a blocking edge on the map edge')
local roomy = base{rows={'....', '....'}, areas={hall={'1,1', '2,1'}, nook={'4,2'}}}
eq(#problems(roomy), 0, 'two named areas')
local am = M.load(roomy)
eq(#am.areas.hall, 2); eq(am.areas.nook[1].x, 4); eq(M.areaOf(am, 2, 1), 'hall'); eq(M.areaOf(am, 3, 1), nil)
assert(mentions(problems(base{areas={hall={'9,9'}}}), 'area hall'), 'an area square off the map')
assert(mentions(problems(base{areas={a={'1,1'}, b={'1,1'}}}), 'in two areas'), 'a square in two areas')
-- A point may sit on terrain no figure can enter when it really does (a cannon on blocking ground, a walker's pad);
-- interior squares are listed, by square or by area.
assert(mentions(problems(base{points={{kind='entrance', at='1,1'}, {kind='token', id='cannon', at='2,2'}}}), 'blocking terrain'), 'not by accident')
eq(#problems(base{points={{kind='entrance', at='1,1'}, {kind='token', id='cannon', at='2,2', onTerrain=true}}}), 0, 'but on purpose')
assert(mentions(problems(base{points={{kind='entrance', at='2,2', onTerrain=true}}}), 'blocking'), 'never the entrance')
local indoors = base{rows={'....', '....'}, areas={hall={'1,1', '2,1'}}, interior={'hall', '4,2'}}
eq(#problems(indoors), 0)
local im = M.load(indoors)
assert(M.isInterior(im, 1, 1) and M.isInterior(im, 2, 1) and M.isInterior(im, 4, 2), 'the hall and 4,2 are interior'); assert(not M.isInterior(im, 3, 1))
assert(mentions(problems(base{interior={'9,9'}}), 'interior 1'), 'an interior square off the map')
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
eq(terminals, 3, 'the mod model has three terminal markers'); eq(doors, 1, 'one door'); eq(crates, 3, 'three crates')
print('Imperial Assault Aftermath placement tests passed')

-- Aftermath's grid, read from the Campaign Guide's mission map (maps/aftermath.lua).
local af = M.load(M.maps.aftermath)
eq(af.w, 12); eq(af.h, 8)
local squares, difficult = 0, {}
for y=1,af.h do for x=1,af.w do
  local t = M.square(af, x, y)
  if t then squares = squares+1 end
  if t=='difficult' then difficult[#difficult+1] = x..','..y end
  assert(t==nil or t=='floor' or t=='difficult', 'only floor and difficult squares, at '..x..','..y)
end end
eq(squares, 69, 'squares on the board'); eq(table.concat(difficult, ' '), '1,6 2,6 2,7', 'the pool by the jungle edge')
for _,s in ipairs({'5,1', '9,2', '11,3', '12,5', '1,7', '7,8', '12,8'}) do
  local x, y = s:match('(%d+),(%d+)'); eq(M.square(af, tonumber(x), tonumber(y)), nil, s..' is off the board')
end
-- Walls: round the red point's nook (4,3 and 4,4), the Storage Room's west, south and lower east sides, one in the jungle.
for _,w in ipairs({{4,2,5,2}, {4,2,4,3}, {3,3,4,3}, {3,4,4,4}, {4,4,4,5}, {3,3,3,4}, {4,5,5,5}, {5,5,5,6}, {6,5,6,6}, {7,5,7,6}, {8,5,8,6}, {8,5,9,5}}) do
  eq(M.edge(af, w[1], w[2], w[3], w[4]), 'wall', 'wall between '..w[1]..','..w[2]..' and '..w[3]..','..w[4])
end
for _,o in ipairs({{4,3,5,3}, {4,4,5,4}, {8,3,9,3}, {8,4,9,4}, {9,4,9,5}, {10,4,10,5}, {7,6,8,6}, {11,7,12,7}, {2,3,2,4}, {3,6,4,6}}) do
  eq(M.edge(af, o[1], o[2], o[3], o[4]), nil, 'open between '..o[1]..','..o[2]..' and '..o[3]..','..o[4])
end
eq(M.edge(af, 6, 3, 6, 4), 'blocked'); eq(M.edge(af, 7, 3, 7, 4), 'blocked'); eq(M.edge(af, 6, 4, 7, 4), 'blocked', 'the shelf in the Storage Room')
eq(M.edge(af, 6, 6, 7, 6), 'door:atrium-door'); eq(M.edge(af, 6, 7, 7, 7), 'door:atrium-door', 'the door is two squares wide')
-- Everything indoors lies behind that door.
local shut = M.reachable(af, 3, 1)
eq(shut['7,6'], nil); eq(shut['6,3'], nil); eq(shut['4,3'], nil); assert(shut['6,7'] and shut['2,7'], 'the jungle side is open')
local open = M.reachable(af, 3, 1, {doorsOpen=true})
assert(open['4,3'] and open['10,8'] and open['12,6'] and open['8,2'], 'with the door open every square can be reached')
local function at(kind, id)
  for _,p in ipairs(M.pointsOf(af, kind)) do if id==nil or p.id==id then return p.x..','..p.y end end
end
eq(at('entrance'), '3,1'); eq(at('deployment', 'green'), '2,7'); eq(at('deployment', 'red'), '4,3')
eq(at('deployment', 'yellow-1'), '1,1'); eq(at('deployment', 'yellow-2'), '12,7')
local list = {}
for _,p in ipairs(M.pointsOf(af, 'terminal')) do list[#list+1] = p.id..'@'..p.x..','..p.y end
eq(table.concat(list, ' '), 'terminal-1@7,2 terminal-2@6,4 terminal-3@3,7 terminal-4@10,8', 'four terminals')
list = {}
for _,p in ipairs(M.pointsOf(af, 'crate')) do list[#list+1] = p.x..','..p.y end
eq(table.concat(list, ' '), '5,2 4,7 11,8', 'three crates')
eq(#af.areas['storage-room'], 16); eq(#af.areas.atrium, 14)
eq(M.areaOf(af, 6, 3), 'storage-room'); eq(M.areaOf(af, 9, 5), 'atrium'); eq(M.areaOf(af, 8, 8), 'atrium'); eq(M.areaOf(af, 7, 6), nil)
eq(table.concat(M.maps.aftermath.tiles, ' '), '07A 10A 18A 22B 25B 32B 35B 36B 36B 38B', 'the guide\'s tile list')
eq(M.maps.aftermath.table, nil, 'not yet placed on the mod\'s table (see alignment)')
assert(M.maps.aftermath.alignment and M.maps.aftermath.alignment:find('do not fit'), 'says why it is not lined up with the mod model')
print('Imperial Assault Aftermath grid tests passed')

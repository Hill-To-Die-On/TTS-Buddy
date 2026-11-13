-- Imperial Assault tactics: the map grid, adjacency and movement. Pure Lua with no Tabletop Simulator calls, Lua 5.2
-- compatible (TTS runs MoonSharp; the tests run it through Fengari), in the style of tts/flamme-rouge/rules.lua.
-- Trust: drafted. The rules are written from memory of the Rules Reference Guide, in our own words. Anything we are
-- not sure of is marked UNSURE here and listed in tts/imperial-assault/tactics/README.md.
--
-- THE GRID FORMAT -------------------------------------------------------------------------------------------------
-- Maps are written in Buddy's map format, tts/imperial-assault/maps/FORMAT.md, and read through its loader IAMap
-- (tts/imperial-assault/maps/map.lua, which must be loaded first). T.buildMap is a thin adapter from that format to
-- the rules' own map; it takes a map definition (as given to IAMap.define) and needs only its rows. In short:
--   rows   = {'..d.#', '.bx..'}   north row first; '.' floor, 'd' difficult, 'b' blocking, 'x' impassable, '#' none
--   walls  = {'3,2 E'}            a wall on that side (N, E, S or W) of that square; the map edge needs none
--   doors  = {{id='door-1', at='5,2 S', colour='red'}}   closed until opened
--   points = {{kind='terminal', id='terminal-red', at='10,2'}, {kind='deployment', id='green', at='7,1'}}
-- Three more from FORMAT.md, in the same notation:
--   impassable = {'3,2 E'}        impassable edges (a railing or a ledge): they stop movement but not sight
--   blocked = {'6,3 S'}           blocking edges (a shelf): like a wall, except that Mobile and Massive figures may cross
--   a door's at may be a list, {'5,2 S', '6,2 S'}, for a door wider than one square
-- What the rules make of it:
--   Squares are (x, y), x from 1 at the west, y from 1 at the north. Corners are (x, y) too, from (0, 0) at the
--   north-west: square (x, y) spans corners (x-1, y-1) to (x, y). Sight lines run between corners.
--   Edges: a wall (or closed door, or the map edge) stops movement, adjacency, counting spaces and sight; a blocking
--   edge does the same except that Mobile and Massive figures may move across it; an impassable edge stops movement only.
--   Points: terminals, crates, mission tokens and objectives are things a figure can interact with (from its own
--   square or next to it). They never block; a point with blocks=true (a mission's own rule) makes its square one no
--   figure may enter, though sight passes over it. Entrances and deployment points are kept for deploying figures.
-- Figures stand on an anchor square (their top-left square) with a footprint w squares wide and h squares tall:
--   1 by 1 for small figures, 2 by 1, 1 by 2 or 2 by 2 for large ones. A position key is 'x,y' for small figures and
--   'x,y:wxh' for any other footprint.
-- Inside the rules an edge has an id: 'h'..cx..','..cy runs along corner row cy from corner (cx-1, cy) to (cx, cy);
--   'v'..cx..','..cy runs along corner column cx from corner (cx, cy-1) to (cx, cy).
IATactics = IATactics or {}
local T = IATactics

local TERRAIN = {floor='clear', difficult='difficult', blocking='blocking', impassable='impassable'}
local CHARACTERS = {['.']=true, d=true, b=true, x=true, ['#']=true}
local INTERACTABLE = {terminal=true, crate=true, token=true, objective=true}

local function key(x, y) return x..','..y end
T.key = key
function T.posKey(x, y, w, h)
  if (w or 1)==1 and (h or 1)==1 then return key(x, y) end
  return x..','..y..':'..w..'x'..h
end
function T.parsePos(k)
  if type(k)~='string' then return nil end
  local x, y, w, h = k:match('^(%-?%d+),(%-?%d+):(%d+)x(%d+)$')
  if x then return tonumber(x), tonumber(y), tonumber(w), tonumber(h) end
  x, y = k:match('^(%-?%d+),(%-?%d+)$')
  if x then return tonumber(x), tonumber(y), 1, 1 end
  return nil
end

local function hEdge(cx, cy) return 'h'..cx..','..cy end
local function vEdge(cx, cy) return 'v'..cx..','..cy end
T.hEdge, T.vEdge = hEdge, vEdge
local SIDE = {
  n=function(x, y) return hEdge(x, y-1) end, s=function(x, y) return hEdge(x, y) end,
  w=function(x, y) return vEdge(x-1, y) end, e=function(x, y) return vEdge(x, y) end,
}
function T.sideEdge(x, y, side) return SIDE[side](x, y) end
-- The edge crossed by an orthogonal step from square (x, y) by (dx, dy).
local function stepEdge(x, y, dx, dy)
  if dx==1 then return vEdge(x, y) elseif dx==-1 then return vEdge(x-1, y)
  elseif dy==1 then return hEdge(x, y) else return hEdge(x, y-1) end
end
T.stepEdge = stepEdge
-- The four edges that meet at corner (cx, cy), each with the direction it runs away from the corner.
local function cornerEdges(cx, cy)
  return {{vEdge(cx, cy), 0, -1}, {vEdge(cx, cy+1), 0, 1}, {hEdge(cx, cy), -1, 0}, {hEdge(cx+1, cy), 1, 0}}
end
T.cornerEdges = cornerEdges
-- The two squares either side of an edge id.
local function edgeSquares(id)
  local kind, cx, cy = id:match('^([hv])(%-?%d+),(%-?%d+)$')
  cx, cy = tonumber(cx), tonumber(cy)
  if kind=='h' then return {cx, cy}, {cx, cy+1} end
  return {cx, cy}, {cx+1, cy}
end
T.edgeSquares = edgeSquares

-- The edge between orthogonal neighbours, from the format's 'x,y S' notation.
local function sideEdge(at)
  local x, y, side = tostring(at):match('^%s*(%d+)%s*,%s*(%d+)%s+([NESW])%s*$')
  if not x then error('an edge is written "x,y side", not "'..tostring(at)..'"') end
  return SIDE[side:lower()](tonumber(x), tonumber(y))
end
T.edgeAt = sideEdge
local function edgeBetween(x, y, x2, y2)
  if x2<x or y2<y then x, y, x2, y2 = x2, y2, x, y end
  if x2==x+1 then return vEdge(x, y) end
  return hEdge(x, y)
end

-- Turn a map definition (Buddy's map format) into the rules' own map. A map that is already built is returned as it is.
function T.buildMap(def)
  assert(type(def)=='table' and type(def.rows)=='table', 'a map needs rows')
  if def.built then return def end
  assert(IAMap and IAMap.load, 'load tts/imperial-assault/maps/map.lua before the tactics')
  for y,row in ipairs(def.rows) do
    for x=1,#row do
      local ch = row:sub(x, x)
      if not CHARACTERS[ch] then error('unknown map character "'..ch..'" at '..key(x, y)) end
    end
  end
  -- IAMap reads the squares, walls and points; doors are read here, so that a door may cover several edges.
  local plain = {}
  for k,v in pairs(def) do if k~='doors' and k~='interior' then plain[k] = v end end
  local loaded = IAMap.load(plain, true)
  local m = {built=true, id=def.id, name=def.name, width=loaded.w, height=loaded.h, squares={}, edges={}, doors={}, doorOf={},
    tokens={}, points={}}
  for y=1,loaded.h do for x=1,loaded.w do
    local terrain = IAMap.square(loaded, x, y)
    if terrain then m.squares[key(x, y)] = {x=x, y=y, terrain=TERRAIN[terrain]} end
  end end
  for k,kind in pairs(loaded.edges) do
    local x, y, x2, y2 = k:match('^(%d+),(%d+)|(%d+),(%d+)$')
    if kind=='wall' then m.edges[edgeBetween(tonumber(x), tonumber(y), tonumber(x2), tonumber(y2))] = 'wall' end
  end
  for _,at in ipairs(def.impassable or {}) do m.edges[sideEdge(at)] = 'impassable' end
  for _,at in ipairs(def.blocked or {}) do m.edges[sideEdge(at)] = 'blocking' end
  -- Interior spaces (proposed map field interior = {'x,y', ...}): Massive figures cannot enter them in a campaign.
  for _,at in ipairs(def.interior or {}) do local sq = m.squares[at]; if sq then sq.interior = true end end
  for _,d in ipairs(def.doors or {}) do
    assert(d.id and not m.doors[d.id], 'each door needs its own id')
    local door = {id=d.id, colour=d.colour, edges={}, open=d.open==true, squares={}}
    for _,at in ipairs(type(d.at)=='table' and d.at or {d.at}) do
      local id = sideEdge(at)
      door.edges[#door.edges+1] = id
      m.doorOf[id] = d.id
      local a, b = edgeSquares(id)
      door.squares[key(a[1], a[2])] = true; door.squares[key(b[1], b[2])] = true
    end
    m.doors[d.id] = door
  end
  -- The edge of the map, and every side of a square that faces no square, is a wall.
  for _,sq in pairs(m.squares) do
    for _,side in ipairs({{'n',0,-1}, {'s',0,1}, {'w',-1,0}, {'e',1,0}}) do
      if not m.squares[key(sq.x+side[2], sq.y+side[3])] then m.edges[SIDE[side[1]](sq.x, sq.y)] = 'wall' end
    end
  end
  for _,p in ipairs(loaded.points) do
    local sq = m.squares[key(p.x, p.y)]
    assert(sq, 'a point off the map at '..key(p.x, p.y))
    m.points[#m.points+1] = {kind=p.kind, id=p.id, colour=p.colour, x=p.x, y=p.y, blocks=p.blocks}
    if p.blocks then sq.object = p.kind; sq.terrain = 'impassable' end
    if INTERACTABLE[p.kind] then
      m.tokens[#m.tokens+1] = {id=p.id or (p.kind..'-'..key(p.x, p.y)), kind=p.kind, colour=p.colour, x=p.x, y=p.y}
    end
  end
  return m
end

-- A point of the map by id (a deployment point, say), or nil.
function T.point(s, id)
  for _,p in ipairs(s.map.points) do if p.id==id then return p end end
  return nil
end

-- What an edge is now, with doors as they stand in this state: 'wall', 'blocking', 'impassable' or nil.
function T.edgeKind(s, id)
  local door = s.map.doorOf[id]
  if door and not s.doors[door].open then return 'wall' end
  if door then return nil end
  return s.map.edges[id]
end
-- Does an edge of this kind stop something of this mode? A wall (or closed door, or the map edge) stops everything. A
-- blocking edge (Blocking Terrain: blocking terrain on one edge of a space) stops movement, sight, counting and
-- adjacency, but Mobile and Massive figures may cross it. An impassable edge stops movement only.
local function blocks(kind, mode)
  if kind=='wall' then return true end
  if kind=='blocking' then return mode~='free' end
  return kind=='impassable' and mode=='move'
end
T.edgeBlocks = blocks

function T.square(s, x, y) return s.map.squares[key(x, y)] end

-- Rule switch, kept for a reading the Rules Reference Guide settled:
--   sightCornersShareEdge (L1): true, the default and the guide's reading, wants the two sight lines to go to two
--   corners of the target square that share an edge; false lets them go to any two corners (the Learn to Play draft).
T.RULES = T.RULES or {sightCornersShareEdge=true}

-- The four squares round a corner, by the diagonal pointing into each.
local QUADRANTS = {{-1,-1}, {1,-1}, {1,1}, {-1,1}}
local function quadrantKey(cx, cy, qx, qy) return key(cx+(qx>0 and 1 or 0), cy+(qy>0 and 1 or 0)) end
T.quadrantKey = quadrantKey

-- What counts as an obstacle at a corner, in each mode (Rules Reference Guide: Adjacent, Line of Sight, Movement and
-- Counting Spaces, and their appendix examples):
--   'sight' (sight lines and adjacency): walls, closed doors, the map edge, blocking terrain;
--   'count' (counting spaces): the same;
--   'move'  (movement): those, impassable edges and impassable spaces too;
--   'free'  (Mobile and Massive figures moving): walls, closed doors and the map edge only.
-- Figures are never obstacles at a corner.
local function hardSquare(sq, mode)
  if not sq then return true end
  if mode=='free' then return false end
  if sq.terrain=='blocking' then return true end
  return mode=='move' and sq.terrain=='impassable'
end

local function sgn(v) if v>0 then return 1 elseif v<0 then return -1 end return 0 end
-- The guide's corner rule: a line (or a diagonal step) that passes through corner (cx, cy) in direction (dx, dy) is
-- stopped there when obstacles meet it from both sides: walls or edges running away from the corner on either side of
-- the line, or obstacle squares diagonally on either side. An obstacle on one side only (the end of a single wall,
-- the corner of one blocking square) lets it pass; walls lying along the line take no side. ignore lists squares that
-- never count (the attacker's and target's own). Used at every corner a sight line touches, its two ends included.
-- The obstacles at a corner in a mode, each as the direction it lies in from the corner ({dx, dy}, plus the square's key
-- for an obstacle square). For sight they are kept with the prepared steps, as lines touch the same corners again and
-- again; while those are being built (building is set), they are worked out afresh.
local building = false
local function obstacleList(s, cx, cy, mode)
  local out = {}
  for _,e in ipairs(cornerEdges(cx, cy)) do
    local kind = T.edgeKind(s, e[1])
    if blocks(kind, mode) then out[#out+1] = {e[2], e[3]} end
  end
  for _,q in ipairs(QUADRANTS) do
    local k = quadrantKey(cx, cy, q[1], q[2])
    if hardSquare(s.map.squares[k], mode) then out[#out+1] = {q[1], q[2], k} end
  end
  return out
end
local function obstacles(s, cx, cy, mode)
  if mode~='sight' or building then return obstacleList(s, cx, cy, mode) end
  local c = T.prepared(s)
  local ck = key(cx, cy)
  local list = c.cornerObstacles[ck]
  if not list then list = obstacleList(s, cx, cy, mode); c.cornerObstacles[ck] = list end
  return list
end
function T.squeezed(s, cx, cy, dx, dy, mode, ignore)
  local plus, minus = false, false
  for _,o in ipairs(obstacles(s, cx, cy, mode)) do
    if not (o[3] and ignore and ignore[o[3]]) then
      local side = sgn(dx*o[2]-dy*o[1])
      if side>0 then plus = true elseif side<0 then minus = true end
    end
  end
  return plus and minus
end

-- The corner rule at one end of a sight line. The line starts (or ends) at corner (cx, cy), which belongs to the square
-- lying diagonally (ux, uy) from it, and leaves the corner in direction (dx, dy). Seen from that square, the line bends
-- through the corner: it is stopped when obstacles lie on both sides of the bend, that is in both of the two angles
-- that the square's diagonal and the line's direction cut round the corner. So a line from the end of a single wall
-- passes in any direction (the guide's appendix example 6), a line from a corner in the middle of a wall may run along
-- the wall or away on its own side but not over to the far side, and a line reaching a target's corner in the middle
-- of a wall gets there only from the target's side (example 3). When the line heads straight back into its own square
-- nothing can stop it there.
function T.squeezedEnd(s, cx, cy, ux, uy, dx, dy, ignore)
  local turn = sgn(ux*dy-uy*dx)
  if turn==0 then
    if ux*dx+uy*dy>0 then return false end
    return T.squeezed(s, cx, cy, dx, dy, 'sight', ignore)
  end
  local inside, outside = false, false
  local function place(rx, ry)
    local a, b = sgn(ux*ry-uy*rx), sgn(rx*dy-ry*dx)
    if a==0 or b==0 then return end -- along the square's diagonal or along the line itself
    if a==turn and b==turn then inside = true else outside = true end
  end
  for _,o in ipairs(obstacles(s, cx, cy, 'sight')) do
    if not (o[3] and ignore and ignore[o[3]]) then place(o[1], o[2]) end
  end
  return inside and outside
end

-- Can something pass from square (x, y) to its neighbour (x+dx, y+dy)?
--   'move'  movement: not across a wall, closed door or impassable edge;
--   'free'  Mobile and Massive figures: not across a wall or closed door;
--   'count' counting spaces: not across a wall or closed door, and never into blocking terrain;
--   'sight' adjacency: not across a wall or closed door.
-- A diagonal step is refused only through a diagonal intersection, by the corner rule above: obstacles on both sides
-- of the step. So a figure may step diagonally past the end of one wall or the corner of one blocking square, but not
-- between a wall and a blocking square, nor across the corner where two walls meet. Which squares a figure may enter
-- at all is decided by the movement rules below, not here.
local function rawStep(s, x, y, dx, dy, mode)
  local target = s.map.squares[key(x+dx, y+dy)]
  if not target or (mode=='count' and target.terrain=='blocking') then return false end
  if dx==0 or dy==0 then return not blocks(T.edgeKind(s, stepEdge(x, y, dx, dy)), mode) end
  local cx, cy = dx>0 and x or x-1, dy>0 and y or y-1
  return not T.squeezed(s, cx, cy, dx, dy, mode)
end

local DIRECTIONS = {{-1,-1}, {0,-1}, {1,-1}, {-1,0}, {1,0}, {-1,1}, {0,1}, {1,1}}
T.DIRECTIONS = DIRECTIONS
local DIRECTION_INDEX = {}
for i,d in ipairs(DIRECTIONS) do DIRECTION_INDEX[(d[1]+1)*3+d[2]+2] = i end
local MODES = {'move', 'free', 'sight', 'count'}

-- Worked out once for each state and each way its doors stand, and kept aside (never saved with the state): every
-- square's legal steps in each mode, every wall (closed doors included) as a segment in corner coordinates, and the
-- corners where something could stop a sight line.
-- A few states at most, newest first: MoonSharp may not honour weak tables, so the cache is kept small by hand.
local cache, CACHE_SIZE = {}, 4
local function cached(s)
  for i,entry in ipairs(cache) do if entry.s==s then return entry.c end end
  return nil
end
local function remember(s, c)
  for i,entry in ipairs(cache) do if entry.s==s then table.remove(cache, i) break end end
  table.insert(cache, 1, {s=s, c=c})
  if #cache>CACHE_SIZE then table.remove(cache) end
end
local function edgeSegment(id)
  local kind, cx, cy = id:match('^([hv])(%-?%d+),(%-?%d+)$')
  cx, cy = tonumber(cx), tonumber(cy)
  if kind=='h' then return {cx-1, cy, cx, cy} end
  return {cx, cy-1, cx, cy}
end
function T.prepared(s)
  local c = cached(s)
  if c and c.map==s.map then
    local same = true
    for id,d in pairs(s.doors) do if c.open[id]~=d.open then same = false break end end
    if same then return c end
  end
  c = {map=s.map, open={}, walls={}, wallSet={}, sightCorners={}, cornerObstacles={}}
  building = true
  for _,m in ipairs(MODES) do c[m] = {} end
  for id,d in pairs(s.doors) do c.open[id] = d.open end
  for k,sq in pairs(s.map.squares) do
    for _,m in ipairs(MODES) do
      local row = {}
      for i,d in ipairs(DIRECTIONS) do row[i] = rawStep(s, sq.x, sq.y, d[1], d[2], m) end
      c[m][k] = row
    end
  end
  local ids, list = {}, {}
  for id in pairs(s.map.edges) do ids[id] = true end
  for id in pairs(s.map.doorOf) do ids[id] = true end
  for id in pairs(ids) do list[#list+1] = id end
  table.sort(list)
  for _,id in ipairs(list) do
    if blocks(T.edgeKind(s, id), 'sight') then
      local w = edgeSegment(id)
      c.walls[#c.walls+1] = w; c.wallSet[id] = true
      c.sightCorners[key(w[1], w[2])] = true; c.sightCorners[key(w[3], w[4])] = true
    end
  end
  for _,sq in pairs(s.map.squares) do
    if sq.terrain=='blocking' then
      for cx=sq.x-1,sq.x do for cy=sq.y-1,sq.y do c.sightCorners[key(cx, cy)] = true end end
    end
  end
  building = false
  remember(s, c)
  return c
end
function T.canStep(s, x, y, dx, dy, mode)
  local row = T.prepared(s)[mode][key(x, y)]
  return row~=nil and row[DIRECTION_INDEX[(dx+1)*3+dy+2]]==true
end

function T.footprint(x, y, w, h)
  local out = {}
  for dy=0,(h or 1)-1 do for dx=0,(w or 1)-1 do out[#out+1] = {x+dx, y+dy} end end
  return out
end
function T.squaresOf(f)
  if f.squares then local out = {} for i,sq in ipairs(f.squares) do out[i] = sq end return out end
  return T.footprint(f.x, f.y, f.w, f.h)
end
-- A figure or an attackable object (Attacking Objects) by id.
function T.thing(s, id) return s.figures[id] or (s.objects and s.objects[id]) end

-- Which figure stands on each square: {['x,y']=id}. Defeated figures are off the map.
function T.occupancy(s)
  local occ = {}
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if f.alive then for _,sq in ipairs(T.squaresOf(f)) do occ[key(sq[1], sq[2])] = id end end
  end
  return occ
end

function T.hasKeyword(u, word) return u.keywords~=nil and u.keywords[word]==true end
-- A keyword on the figure's card, or one a class card gives it (Jetpacks: Mobile).
function T.figureHas(f, word) return T.hasKeyword(f.unit, word) or (f.extraKeywords~=nil and f.extraKeywords[word]==true) end
local function freeMover(f) return T.figureHas(f, 'mobile') or T.figureHas(f, 'massive') end
local function massive(f) return T.figureHas(f, 'massive') end
T.isMassive = massive

-- May figure f enter square sq (whose occupant, if any, is who)? Blocking and impassable spaces only for Mobile and
-- Massive figures; a Massive figure never enters a square holding another Massive figure.
local function mayEnter(s, f, sq, who)
  if not sq then return false end
  if sq.interior and s.mode~='skirmish' and massive(f) then return false end
  if not freeMover(f) and (sq.terrain=='blocking' or sq.terrain=='impassable') then return false end
  if who and who~=f.id and massive(f) and massive(s.figures[who]) then return false end
  return true
end
local function canStepBy(prep, mode, x, y, dx, dy)
  local row = prep[mode][key(x, y)]
  return row~=nil and row[DIRECTION_INDEX[(dx+1)*3+dy+2]]==true
end

-- Moving from one position to the next costs 1 movement point, plus 1 if any square entered is difficult terrain, plus
-- 1 if a hostile figure stands in any square entered (both, for a square with both). Mobile and Massive figures pay
-- neither extra, may move through blocking and impassable terrain and impassable edges, and only walls and closed
-- doors stop them (Rules Reference Guide: Mobile, Massive).
-- Large figures: they slide one square orthogonally, never diagonally, keeping their shape, each of their squares
-- making a legal step and the extra costs paid once a point however many squares are entered; a base longer one way
-- than the other may instead turn a quarter for 1 point, keeping at least half the squares it had (Large Figures).
local function steps(s, f, x, y, w, h, occ, free, prep)
  local out = {}
  local mode = free and 'free' or 'move'
  -- Art of Movement: no extra cost for difficult terrain or hostile figures, without Mobile's other freedoms.
  local plain = free or (f.cards~=nil and f.cards.artOfMovement==true)
  if w==1 and h==1 then
    -- Small figures, the common case, straight from the prepared steps.
    local row = prep[mode][key(x, y)]
    for i,d in ipairs(DIRECTIONS) do
      if row[i] then
        local nx, ny = x+d[1], y+d[2]
        local k = key(nx, ny)
        local target = s.map.squares[k]
        local who = occ[k]
        if mayEnter(s, f, target, who) then
          local cost = 1
          if not plain then
            if target.terrain=='difficult' then cost = cost+1 end
            if who and who~=f.id and T.hostile(s.figures[who], f) and not s.figures[who].incapacitated then cost = cost+1 end
          end
          out[#out+1] = {x=nx, y=ny, w=1, h=1, cost=cost}
        end
      end
    end
    return out
  end
  local old = {}
  for _,sq in ipairs(T.footprint(x, y, w, h)) do old[key(sq[1], sq[2])] = true end
  local function try(nx, ny, nw, nh, check)
    local cost, extraTerrain, extraHostile = 1, false, false
    for _,sq in ipairs(T.footprint(nx, ny, nw, nh)) do
      local k = key(sq[1], sq[2])
      if not old[k] then
        local target = s.map.squares[k]
        if not mayEnter(s, f, target, occ[k]) then return end
        if not check(sq[1], sq[2]) then return end
        if target.terrain=='difficult' then extraTerrain = true end
        local who = occ[k]
        if who and who~=f.id and T.hostile(s.figures[who], f) and not s.figures[who].incapacitated then extraHostile = true end
      end
    end
    if not plain then cost = cost+(extraTerrain and 1 or 0)+(extraHostile and 1 or 0) end
    out[#out+1] = {x=nx, y=ny, w=nw, h=nh, cost=cost}
  end
  for _,d in ipairs(DIRECTIONS) do
    local dx, dy = d[1], d[2]
    if dx==0 or dy==0 then
      local okAll = true
      for _,sq in ipairs(T.footprint(x, y, w, h)) do
        if not canStepBy(prep, mode, sq[1], sq[2], dx, dy) then okAll = false break end
      end
      if okAll then try(x+dx, y+dy, w, h, function() return true end) end
    end
  end
  if w~=h then
    -- Turn a quarter: the new footprint keeps at least half the old squares, and each new square is one orthogonal
    -- step from a kept square.
    local nw, nh = h, w
    for ax=x-nw+1, x+w-1 do for ay=y-nh+1, y+h-1 do
      local keeps = {}
      for _,sq in ipairs(T.footprint(ax, ay, nw, nh)) do if old[key(sq[1], sq[2])] then keeps[#keeps+1] = sq end end
      if #keeps*2>=w*h then
        try(ax, ay, nw, nh, function(sx, sy)
          for _,kq in ipairs(keeps) do
            local dx, dy = sx-kq[1], sy-kq[2]
            if math.abs(dx)+math.abs(dy)==1 and canStepBy(prep, mode, kq[1], kq[2], dx, dy) then return true end
          end
          return false
        end)
      end
    end end
  end
  return out
end

-- May figure f stop at this position? Every square on the map; no blocking or impassable terrain, unless the figure
-- is Mobile or Massive (both may stop there, by the guide); no other figure, unless f is Massive (then the figures
-- there are pushed aside, see T.pushAside), but never another Massive figure.
local function canEnd(s, f, x, y, w, h, occ)
  for _,sq in ipairs(T.footprint(x, y, w, h)) do
    local k = key(sq[1], sq[2])
    local target = s.map.squares[k]
    if not mayEnter(s, f, target, occ[k]) then return false end
    if occ[k] and occ[k]~=f.id and not massive(f) then return false end
  end
  return true
end

-- Hostile: figures of the two sides; a neutral figure (side 'neutral', a captive, say) is hostile to neither.
function T.hostile(a, b) return a.side~=b.side and a.side~='neutral' and b.side~='neutral' end

-- Terrain a mission sets during play (barricades, rubble): kind is 'blocking', 'impassable', 'difficult', or nil for
-- clear. The state takes its own copy of the map's squares, so the built map and other states are untouched.
function T.setTerrain(s, at, kind)
  local m = {}
  for k,v in pairs(s.map) do m[k] = v end
  m.squares = {}
  for k,sq in pairs(s.map.squares) do m.squares[k] = sq end
  m.blocking = nil
  local sq = m.squares[at]
  assert(sq, 'no square '..tostring(at))
  m.squares[at] = {x=sq.x, y=sq.y, terrain=kind or 'clear', object=sq.object}
  s.map = m
end

-- Every position figure id can reach and stop on with mp movement points: {[posKey]={x=, y=, w=, h=, cost=}}.
-- A figure may pass through friendly and hostile figures but not stop on any figure (a Massive one may, pushing them),
-- and never enters blocking or impassable terrain unless it is Mobile or Massive. Its own position is left out.
function T.reach(s, id, mp)
  local f = s.figures[id]
  -- doorNoBlock (a mission's rule): a closed door does not block the movement of a figure of that side next to it; a
  -- figure crossing a door is next to it, so for that side's figures closed doors stand open while moving.
  if s.doorNoBlock and s.doorNoBlock[f.side] then
    local shut = {}
    for did,d in pairs(s.doors) do if not d.open then shut[#shut+1] = did; d.open = true end end
    if #shut>0 then
      s.doorNoBlock[f.side] = nil
      local out = T.reach(s, id, mp)
      s.doorNoBlock[f.side] = true
      for _,did in ipairs(shut) do s.doors[did].open = false end
      return out
    end
  end
  local occ = T.occupancy(s)
  local free = freeMover(f)
  local prep = T.prepared(s)
  local start = T.posKey(f.x, f.y, f.w, f.h)
  local best, at, queue = {[start]=0}, {[start]={x=f.x, y=f.y, w=f.w, h=f.h}}, {start}
  while #queue>0 do
    local bi = 1
    for i=2,#queue do if best[queue[i]]<best[queue[bi]] then bi = i end end
    local k = table.remove(queue, bi)
    local p = at[k]
    for _,step in ipairs(steps(s, f, p.x, p.y, p.w, p.h, occ, free, prep)) do
      local nk, cost = T.posKey(step.x, step.y, step.w, step.h), best[k]+step.cost
      if cost<=mp and (best[nk]==nil or cost<best[nk]) then
        best[nk] = cost; at[nk] = step; queue[#queue+1] = nk
      end
    end
  end
  local out = {}
  for k,cost in pairs(best) do
    local p = at[k]
    if k~=start and canEnd(s, f, p.x, p.y, p.w, p.h, occ) then out[k] = {x=p.x, y=p.y, w=p.w, h=p.h, cost=cost} end
  end
  return out
end

-- After a Massive figure stops on squares holding other figures, each of them is pushed to the closest empty square it
-- may stand on, the mover's friendly figures first (Massive). Counted as spaces are counted; ties go north, then west
-- (the guide leaves the choice to each figure's controller: UNSURE, simplified). Returns the ids pushed.
function T.pushAside(s, mover)
  local m = s.figures[mover]
  local mine = {}
  for _,sq in ipairs(T.squaresOf(m)) do mine[key(sq[1], sq[2])] = true end
  local victims = {}
  for _,id in ipairs(s.order) do
    local o = s.figures[id]
    if o.alive and id~=mover then
      for _,sq in ipairs(T.squaresOf(o)) do if mine[key(sq[1], sq[2])] then victims[#victims+1] = o break end end
    end
  end
  table.sort(victims, function(a, b)
    local fa, fb = a.side==m.side, b.side==m.side
    if fa~=fb then return fa end
    return a.id<b.id
  end)
  local pushed = {}
  for _,o in ipairs(victims) do
    local occ = T.occupancy(s)
    local prep = T.prepared(s).count
    local dist, queue, head = {}, {}, 1
    for _,sq in ipairs(T.squaresOf(o)) do dist[key(sq[1], sq[2])] = 0; queue[#queue+1] = sq end
    local spots = {}
    while head<=#queue do
      local sq = queue[head]; head = head+1
      local k = key(sq[1], sq[2])
      local row = prep[k]
      for i,d in ipairs(DIRECTIONS) do
        local nx, ny = sq[1]+d[1], sq[2]+d[2]
        local nk = key(nx, ny)
        if row and row[i] and dist[nk]==nil then dist[nk] = dist[k]+1; queue[#queue+1] = {nx, ny} end
      end
    end
    for k,d in pairs(dist) do
      local x, y = T.parsePos(k)
      local ok = true
      for _,sq in ipairs(T.footprint(x, y, o.w, o.h)) do
        local sk = key(sq[1], sq[2])
        local here = s.map.squares[sk]
        if not here or here.terrain=='blocking' or here.terrain=='impassable' or (occ[sk] and occ[sk]~=o.id) or mine[sk] then ok = false end
      end
      if ok then spots[#spots+1] = {x=x, y=y, d=d} end
    end
    table.sort(spots, function(a, b) if a.d~=b.d then return a.d<b.d elseif a.y~=b.y then return a.y<b.y end return a.x<b.x end)
    if spots[1] then o.x, o.y = spots[1].x, spots[1].y; pushed[#pushed+1] = o.id end
  end
  return pushed
end

-- The same, as a list sorted by key, so that choices come out in the same order everywhere.
function T.reachList(s, id, mp)
  local r = T.reach(s, id, mp)
  local keys = {}
  for k in pairs(r) do keys[#keys+1] = k end
  table.sort(keys)
  local out = {}
  for i,k in ipairs(keys) do out[i] = r[k]; out[i].key = k end
  return out
end

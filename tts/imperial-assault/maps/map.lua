-- Imperial Assault map grids in Buddy's own format (tts/imperial-assault/maps/FORMAT.md): loading, checking and the
-- structural questions the tactics engine asks (which square is what, what lies on an edge, where the points are).
-- Pure Lua, no TTS calls. Movement and line of sight rules live in tts/imperial-assault/tactics/.
IAMap = IAMap or {maps={}}
local M = IAMap

M.TERRAIN = {['.']='floor', d='difficult', b='blocking', x='impassable'}
M.ENTER = {floor=true, difficult=true}          -- terrain a figure may move into
M.SEE = {floor=true, difficult=true, impassable=true} -- terrain line of sight passes over
M.KINDS = {entrance=true, deployment=true, terminal=true, crate=true, token=true, objective=true}
local SIDES = {N={0,-1}, E={1,0}, S={0,1}, W={-1,0}}

local function parseAt(at)
  if type(at)~='string' then return nil end
  local x, y = string.match(at, '^%s*(%d+)%s*,%s*(%d+)%s*$')
  return tonumber(x), tonumber(y)
end
local function parseEdge(at)
  if type(at)~='string' then return nil end
  local x, y, side = string.match(at, '^%s*(%d+)%s*,%s*(%d+)%s+([NESW])%s*$')
  return tonumber(x), tonumber(y), side
end
-- The edge between two orthogonal neighbours, as one key whichever side it was written from.
local function edgeKey(x, y, x2, y2)
  if x2<x or y2<y then x, y, x2, y2 = x2, y2, x, y end
  return x..','..y..'|'..x2..','..y2
end
M.edgeKey = edgeKey
local function neighbour(x, y, side) local d = SIDES[side]; return x+d[1], y+d[2] end

local function terrainAt(def, x, y)
  local row = def.rows and def.rows[y]
  if type(row)~='string' or x<1 or x>#row then return nil end
  return M.TERRAIN[string.sub(row, x, x)]
end

-- Every problem with a map definition (an empty list if it's sound).
function M.validate(def)
  local problems = {}
  local function bad(text) problems[#problems+1] = text end
  if type(def)~='table' then return {'not a table'} end
  if type(def.id)~='string' or not string.match(def.id, '^[a-z0-9%-]+$') then bad('id should be lower-case letters, digits and dashes') end
  for _,k in ipairs({'how', 'sure', 'trust'}) do if type(def[k])~='string' then bad('missing '..k) end end
  if type(def.rows)~='table' or #def.rows==0 then bad('no rows'); return problems end
  local w = #def.rows[1]
  for y,row in ipairs(def.rows) do
    if type(row)~='string' or #row~=w then bad('row '..y..' is not '..w..' squares long') end
    if type(row)=='string' then
      for x=1,#row do local c = string.sub(row, x, x); if c~='#' and not M.TERRAIN[c] then bad('unknown square "'..c..'" at '..x..','..y) end end
    end
  end
  local seen = {}
  local function edge(at, what)
    local x, y, side = parseEdge(at)
    if not x then bad(what..' "'..tostring(at)..'" is not written "x,y side"'); return end
    local x2, y2 = neighbour(x, y, side)
    if not terrainAt(def, x, y) and not terrainAt(def, x2, y2) then bad(what..' '..at..' is not next to any square'); return end
    if not terrainAt(def, x, y) or not terrainAt(def, x2, y2) then bad(what..' '..at..' is on the map edge, which is a wall already'); return end
    local key = edgeKey(x, y, x2, y2)
    if seen[key] then bad(what..' '..at..' is on an edge already listed') end
    seen[key] = true
  end
  for _,at in ipairs(def.walls or {}) do edge(at, 'wall') end
  for _,at in ipairs(def.impassable or {}) do edge(at, 'impassable edge') end
  for _,at in ipairs(def.blocked or {}) do edge(at, 'blocking edge') end
  local inArea = {}
  for name,list in pairs(def.areas or {}) do
    for _,at in ipairs(list) do
      local x, y = parseAt(at)
      if not x or not terrainAt(def, x, y) then bad('area '..tostring(name)..': '..tostring(at)..' is not a square on the map')
      elseif inArea[at] and inArea[at]~=name then bad('square '..at..' is in two areas, '..inArea[at]..' and '..tostring(name))
      else inArea[at] = name end
    end
  end
  local doorIds = {}
  for _,d in ipairs(def.doors or {}) do
    if type(d)~='table' or type(d.id)~='string' then bad('a door needs an id') else
      if doorIds[d.id] then bad('door id '..d.id..' is used twice') end
      doorIds[d.id] = true
      if type(d.at)=='table' then
        if #d.at==0 then bad('door '..d.id..' lists no edges') end
        for _,at in ipairs(d.at) do edge(at, 'door '..d.id) end
      else
        edge(d.at, 'door '..d.id)
      end
    end
  end
  local entrance = nil
  for n,p in ipairs(def.points or {}) do
    local x, y = parseAt(p.at)
    if not M.KINDS[p.kind] then bad('point '..n..' has unknown kind '..tostring(p.kind)) end
    if not x then bad('point '..n..' ('..tostring(p.kind)..') has no square')
    else
      local t = terrainAt(def, x, y)
      if not t then bad('point '..n..' ('..tostring(p.kind)..') at '..p.at..' is off the map')
      elseif not M.ENTER[t] and not (p.onTerrain and p.kind~='entrance') then bad('point '..n..' ('..tostring(p.kind)..') at '..p.at..' is on '..t..' terrain (onTerrain=true if it really sits there)') end
      if p.kind=='entrance' and not entrance then entrance = {x, y} end
    end
  end
  for i,at in ipairs(def.interior or {}) do
    local x, y = parseAt(at)
    if not (x and terrainAt(def, x, y)) and not (def.areas and def.areas[at]) then bad('interior '..i..': '..tostring(at)..' is neither a square on the map nor an area') end
  end
  if #problems>0 then return problems end
  if not entrance and def.reachFrom then -- a map with no entrance (heroes deploy anywhere) names a square to walk from
    local x, y = parseAt(def.reachFrom)
    if x and M.ENTER[terrainAt(def, x, y) or ''] then entrance = {x, y} else bad('reachFrom '..tostring(def.reachFrom)..' is not a square a figure can enter') end
  end
  if not entrance then bad('no entrance (or reachFrom)'); return problems end
  local m = M.load(def, true)
  local reach = M.reachable(m, entrance[1], entrance[2], {doorsOpen=true})
  for y=1,m.h do for x=1,m.w do
    if M.ENTER[m.squares[y][x] or ''] and not reach[x..','..y] then bad('square '..x..','..y..' cannot be reached from the entrance') end
  end end
  return problems
end

-- A loaded map: squares[y][x] is the terrain name (nil for no square), edges[key] is 'wall', 'impassable', 'blocked' or 'door:<id>'; areas[name] lists its squares.
function M.load(def, skipCheck)
  if not skipCheck then
    local problems = M.validate(def)
    if #problems>0 then error('map '..tostring(def.id)..': '..problems[1], 2) end
  end
  local m = {id=def.id, name=def.name, def=def, w=#def.rows[1], h=#def.rows, squares={}, edges={}, doors={}, points={}}
  for y,row in ipairs(def.rows) do
    m.squares[y] = {}
    for x=1,#row do m.squares[y][x] = M.TERRAIN[string.sub(row, x, x)] end
  end
  for _,at in ipairs(def.walls or {}) do
    local x, y, side = parseEdge(at); local x2, y2 = neighbour(x, y, side)
    m.edges[edgeKey(x, y, x2, y2)] = 'wall'
  end
  for _,at in ipairs(def.impassable or {}) do
    local x, y, side = parseEdge(at); local x2, y2 = neighbour(x, y, side)
    m.edges[edgeKey(x, y, x2, y2)] = 'impassable'
  end
  for _,at in ipairs(def.blocked or {}) do
    local x, y, side = parseEdge(at); local x2, y2 = neighbour(x, y, side)
    m.edges[edgeKey(x, y, x2, y2)] = 'blocked'
  end
  m.areas, m.areaAt = {}, {}
  for name,list in pairs(def.areas or {}) do
    m.areas[name] = {}
    for _,at in ipairs(list) do
      local x, y = parseAt(at)
      m.areas[name][#m.areas[name]+1] = {x=x, y=y}
      m.areaAt[x..','..y] = name
    end
  end
  for _,d in ipairs(def.doors or {}) do
    local door = {id=d.id, colour=d.colour, edges={}}
    for _,at in ipairs(type(d.at)=='table' and d.at or {d.at}) do
      local x, y, side = parseEdge(at); local x2, y2 = neighbour(x, y, side)
      m.edges[edgeKey(x, y, x2, y2)] = 'door:'..d.id
      door.edges[#door.edges+1] = {a={x, y}, b={x2, y2}}
    end
    door.a, door.b = door.edges[1].a, door.edges[1].b
    m.doors[d.id] = door
  end
  for _,p in ipairs(def.points or {}) do
    local x, y = parseAt(p.at)
    m.points[#m.points+1] = {kind=p.kind, id=p.id, colour=p.colour, size=p.size, blocks=p.blocks==true, onTerrain=p.onTerrain==true, x=x, y=y}
  end
  return m
end

function M.define(def)
  M.maps[def.id] = def
  return def
end

-- The terrain of a square, or nil if there is no square there.
function M.square(m, x, y) return m.squares[y] and m.squares[y][x] end
-- What lies between two orthogonally adjacent squares: nil (open), 'wall', 'impassable', 'blocked', 'edge' (the map edge) or 'door:<id>'.
function M.edge(m, x, y, x2, y2)
  if math.abs(x-x2)+math.abs(y-y2)~=1 then error('not orthogonal neighbours', 2) end
  if not M.square(m, x, y) or not M.square(m, x2, y2) then return 'edge' end
  return m.edges[edgeKey(x, y, x2, y2)]
end
-- Is a square interior (Massive figures cannot enter interior spaces in a campaign)? def.interior lists squares or
-- area names.
function M.isInterior(m, x, y)
  for _,at in ipairs(m.def.interior or {}) do
    if at==x..','..y then return true end
    for _,sq in ipairs((m.areas or {})[at] or {}) do if sq.x==x and sq.y==y then return true end end
  end
  return false
end

-- The named area a square belongs to (a mission's "Storage Room"), or nil.
function M.areaOf(m, x, y) return m.areaAt and m.areaAt[x..','..y] end
-- Points of one kind (all points if kind is nil).
function M.pointsOf(m, kind)
  local out = {}
  for _,p in ipairs(m.points) do if not kind or p.kind==kind then out[#out+1] = p end end
  return out
end
-- Squares reachable by orthogonal steps from x,y over enterable terrain. opts.doorsOpen treats every door as open;
-- opts.open = {doorId=true} opens some. Figures and movement costs are ignored: this checks the map, not a move.
function M.reachable(m, x, y, opts)
  opts = opts or {}
  local seen, queue = {[x..','..y]=true}, {{x, y}}
  while #queue>0 do
    local at = table.remove(queue, 1)
    for _,d in pairs(SIDES) do
      local nx, ny = at[1]+d[1], at[2]+d[2]
      local t = M.square(m, nx, ny)
      if t and M.ENTER[t] and not seen[nx..','..ny] then
        local e = M.edge(m, at[1], at[2], nx, ny)
        local door = e and string.match(e, '^door:(.+)$')
        if not e or (door and (opts.doorsOpen or (opts.open and opts.open[door]))) then
          seen[nx..','..ny] = true
          queue[#queue+1] = {nx, ny}
        end
      end
    end
  end
  return seen
end

-- Shared checks for the Core campaign's grey and agenda side mission tests (test/ia-mission-<id>.lua): loading a
-- mission with its grid, checking the grid, setting the mission up in the tactics engine, and small assertions.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')

IASideKit = {}
local K = IASideKit
local M, T = IAMission, IATactics

function K.eq(a, b, label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
function K.yes(v, label) if not v then error((label or 'check')..' should hold', 2) end end
function K.no(v, label) if v then error((label or 'check')..' should not hold', 2) end end
function K.list(t) return table.concat(t or {}, ' ') end
function K.copy(t) if type(t)~='table' then return t end local o = {} for k,v in pairs(t) do o[k] = K.copy(v) end return o end
function K.ids(xs) local o = {} for i,x in ipairs(xs or {}) do o[i] = x.id end return K.list(o) end

-- Loads the grid and the mission file for an id; returns the mission and its grid definition.
function K.load(id)
  dofile('tts/imperial-assault/maps/'..id..'.lua')
  dofile('tts/imperial-assault/missions/'..id..'.lua')
  local m, grid = IAMissions[id], IAMap.maps[id]
  assert(m, 'mission '..id..' loads'); assert(grid, 'grid '..id..' loads')
  return m, grid
end

-- The grid passes the map format's checks, and every square a figure can enter is reachable from the entrance with
-- every door open, as test/ia-maps.lua checks for the maps it loads.
function K.checkGrid(grid)
  local problems = IAMap.validate(grid)
  assert(#problems==0, grid.id..': '..tostring(problems[1]))
  local map = IAMap.load(grid)
  local entrance = IAMap.pointsOf(map, 'entrance')[1]
  assert(entrance, grid.id..' has an entrance')
  local reach = IAMap.reachable(map, entrance.x, entrance.y, {doorsOpen=true})
  local squares = 0
  for y=1,map.h do for x=1,map.w do
    if IAMap.ENTER[IAMap.square(map, x, y) or ''] then
      squares = squares+1
      assert(reach[x..','..y], grid.id..': '..x..','..y..' reachable from the entrance')
    end
  end end
  return map, squares
end

-- Every terminal, crate, token, door and point the mission names is on the grid where the mission says.
function K.objectsOnGrid(m, grid)
  local points = {}
  for _,p in ipairs(grid.points or {}) do if p.id then points[p.id] = p end end
  for _,t in ipairs(m.tokens or {}) do
    if t.at then
      local p = points[t.id]
      assert(p and p.at==t.at, 'token '..t.id..' is on the grid at '..tostring(t.at))
    end
  end
  local doors = {}
  for _,d in ipairs(grid.doors or {}) do doors[d.id] = d end
  for _,o in ipairs(m.map.objects or {}) do
    if o.kind=='door' then
      local d = doors[o.id]
      assert(d, 'door '..o.id..' is on the grid')
      local a = type(o.at)=='table' and o.at or {o.at}
      local b = type(d.at)=='table' and d.at or {d.at}
      K.eq(K.list(a), K.list(b), 'door '..o.id..' edges')
    end
  end
end

local function square(at) local x, y = at:match('^(%d+),(%d+)$'); return {tonumber(x), tonumber(y)} end
K.square = square

-- The square of a grid point by id, as x, y.
function K.point(grid, id)
  for _,p in ipairs(grid.points or {}) do
    if p.id==id or (id=='entrance' and p.kind=='entrance') then local s = square(p.at); return s[1], s[2] end
  end
  error('no point '..tostring(id)..' on '..grid.id)
end

-- Sets the mission up in the tactics engine: a hero at the entrance (the mission's required hero if it names one, or
-- extra Rebel groups given), and each initial Imperial group on its starting squares, every one with its own unit.
function K.tactics(m, grid, opts)
  opts = opts or {}
  local groups = {}
  for _,g in ipairs(opts.rebels or {}) do groups[#groups+1] = g end
  if not opts.rebels then
    local map = IAMap.load(grid)
    local e = IAMap.pointsOf(map, 'entrance')[1]
    local hero = opts.hero or (m.setup.requiredHeroes or {})[1] or 'fenn'
    groups[1] = {id='heroes', side='rebel', unit=hero, figures={{id=hero, at={e.x, e.y}}}}
  end
  local seen = {}
  for _,g in ipairs(m.setup.initial) do
    assert(T.UNITS[g], g..' is a unit of the roster')
    if not seen[g] then
      seen[g] = true
      local size = (opts.sizes or {})[g]
      local groupsOf = IAMission.positionGroups((m.setup.positions or {})[g])
      assert(#groupsOf>0, g..' has starting squares')
      for gi,squares in ipairs(groupsOf) do
        local gid = gi==1 and g or g..'-'..gi
        local figs = {}
        for i,at in ipairs(squares) do figs[i] = {id=gid..'-'..i, at=square(at), w=size and size[1], h=size and size[2]} end
        groups[#groups+1] = {id=gid, side='imperial', unit=g, figures=figs}
      end
    end
  end
  local allow = {}
  for _,r in ipairs(m.rules or {}) do for k,v in pairs(r.allow or {}) do allow[k] = v end end
  local s = T.new{map=grid, threat=m.setup.threat, threatLevel=m.setup.threatLevel, groups=groups, allow=allow}
  K.eq(T.check(s), nil, m.id..': a legal starting position')
  return s
end

-- Plays a list of facts through a fresh tracker and returns the tracker and the last result.
function K.play(m, facts, opts)
  local ms = M.new(m, opts)
  local out
  for _,f in ipairs(facts) do out = M.notify(ms, f) end
  return ms, out
end

-- The ids of the events that fired in a result.
function K.fired(out) return K.ids(out and out.events) end

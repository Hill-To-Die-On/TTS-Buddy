-- Imperial Assault tactics: line of sight, adjacency and counting spaces. Pure Lua with no Tabletop Simulator calls,
-- Lua 5.2 compatible. Trust: settled against the Rules Reference Guide and its appendix of examples (12 November 2026),
-- in our own words.
--
-- LINE OF SIGHT, as the guide rules it:
--   The attacker picks one corner of a square it stands in and traces two straight lines to two corners of one of the
--   target's squares that share an edge (T.RULES.sightCornersShareEdge = false allows any two corners). The two lines
--   may not overlap. If both lines are clear, the attacker has line of sight. A line may start and end on any corner.
--   A line is blocked by:
--   * crossing a wall (or closed door, or the map edge) through the middle of the edge it covers;
--   * passing through the inside of a square with blocking terrain, or with a figure other than the attacker and the
--     target (no figure blocks a line to or from a Massive figure);
--   * passing through a corner where walls or blocking terrain meet it from both sides (the corner rule in map.lua,
--     T.squeezed); at its two ends, bending through the corner from the attacker's or target's square with such
--     obstacles on both sides of the bend (T.squeezedEnd).
--   It may run along walls, doors, blocked squares and figures, touch their corners, and pass the end of a single
--   wall, or between a figure and a wall, blocked square or other figure.
--   Difficult and impassable terrain never block sight. Adjacent figures always have line of sight to each other.
--   Sight need not be two-way: the guide says a figure can sometimes see one that cannot see it back.
-- All of this is exact: corners are whole numbers and every test is done with whole-number cross products.
IATactics = IATactics or {}
local T = IATactics
local key = T.key

local function sgn(v) if v>0 then return 1 elseif v<0 then return -1 end return 0 end
local function cross(ax, ay, bx, by) return ax*by-ay*bx end
local function orient(ax, ay, bx, by, cx, cy) return sgn(cross(bx-ax, by-ay, cx-ax, cy-ay)) end
local XY = {}
local function xyOf(k)
  local p = XY[k]
  if not p then local x, y = k:match('^(%-?%d+),(%-?%d+)$'); p = {tonumber(x), tonumber(y)}; XY[k] = p end
  return p
end
local function gcd(a, b) while b~=0 do a, b = b, a%b end return a end

-- Does segment P-Q cross wall segment A-B, passing from one side to the other through its middle? Touching it at an
-- end, or running along it, is not crossing (corners are the corner rule's business).
local function crossesWall(px, py, qx, qy, ax, ay, bx, by)
  return orient(px, py, qx, qy, ax, ay)*orient(px, py, qx, qy, bx, by)<0
    and orient(ax, ay, bx, by, px, py)*orient(ax, ay, bx, by, qx, qy)<0
end

-- Does segment P-Q pass through the open inside of square (x, y), which spans corners (x-1, y-1) to (x, y)? Each axis
-- limits t (0 <= t <= 1 along the line) to an open interval; the line is inside when the intervals overlap.
-- Bounds are fractions n/d with d > 0, compared by cross-multiplying.
local function crossesSquare(px, py, qx, qy, x, y)
  local loN, loD, hiN, hiD = 0, 1, 1, 1
  local function limit(p, d, lo, hi)
    if d==0 then return p>lo and p<hi end
    local enterN, exitN, den = nil, nil, nil
    if d>0 then enterN, exitN, den = lo-p, hi-p, d else enterN, exitN, den = p-hi, p-lo, -d end
    if enterN*loD>loN*den then loN, loD = enterN, den end
    if exitN*hiD<hiN*den then hiN, hiD = exitN, den end
    return true
  end
  if not limit(px, qx-px, x-1, x) then return false end
  if not limit(py, qy-py, y-1, y) then return false end
  return loN*hiD<hiN*loD
end

-- The same crossing question, quicker, for a wall that is one grid edge {ax, ay, bx, by} (ax <= bx, ay <= by): where
-- does the line cross the wall's grid line, and is that point strictly inside the edge? Only called when the wall is
-- inside the line's bounding box.
local function wallHit(px, py, qx, qy, w)
  local dx, dy = qx-px, qy-py
  if w[1]==w[3] then
    local c = w[1]
    if dx==0 or c==px or c==qx then return false end
    local n = py*dx+dy*(c-px) -- the crossing's y, times dx
    if dx>0 then return n>w[2]*dx and n<w[4]*dx end
    return n<w[2]*dx and n>w[4]*dx
  end
  local c = w[2]
  if dy==0 or c==py or c==qy then return false end
  local n = px*dy+dx*(c-py) -- the crossing's x, times dy
  if dy>0 then return n>w[1]*dy and n<w[3]*dy end
  return n<w[1]*dy and n>w[3]*dy
end
-- Both, for the tests that check one against the other.
T.wallHitReference = function(px, py, qx, qy, w) return crossesWall(px, py, qx, qy, w[1], w[2], w[3], w[4]) end
T.wallHit = wallHit

-- Is the line from corner P to corner Q clear? (ux, uy) and (vx, vy) point diagonally from P into the attacker's
-- square and from Q into the target's square; they matter only when P and Q are the same corner, where the "line" runs
-- from the attacker's square to the target's through that corner. blockers: square keys that block (blocking terrain
-- and figures other than the attacker and target); ignore: the attacker's and target's squares, which never count.
function T.clearLine(s, px, py, ux, uy, qx, qy, vx, vy, blockers, ignore)
  ignore = ignore or {}
  if px==qx and py==qy then return not T.squeezedEnd(s, px, py, ux, uy, vx, vy, ignore) end
  local prep = T.prepared(s)
  local dx, dy = qx-px, qy-py
  local x0, x1, y0, y1 = math.min(px, qx), math.max(px, qx), math.min(py, qy), math.max(py, qy)
  for _,w in ipairs(prep.walls) do
    if w[3]>=x0 and w[1]<=x1 and w[4]>=y0 and w[2]<=y1 and wallHit(px, py, qx, qy, w) then return false end
  end
  for k in pairs(blockers) do
    local p = xyOf(k)
    local x, y = p[1], p[2]
    if x>x0 and x<=x1 and y>y0 and y<=y1 and crossesSquare(px, py, qx, qy, x, y) then return false end
  end
  local g = gcd(math.abs(dx), math.abs(dy))
  local sx, sy = math.floor(dx/g), math.floor(dy/g) -- whole numbers, so corner keys read "3,1" and not "3.0,1.0"
  for i=0,g do
    local cx, cy = px+i*sx, py+i*sy
    if prep.sightCorners[key(cx, cy)] then
      local stopped = nil
      if i==0 then stopped = T.squeezedEnd(s, cx, cy, ux, uy, sx, sy, ignore)
      elseif i==g then stopped = T.squeezedEnd(s, cx, cy, vx, vy, -sx, -sy, ignore)
      else stopped = T.squeezed(s, cx, cy, sx, sy, 'sight', ignore) end
      if stopped then return false end
    end
  end
  return true
end

-- Covert: figure f (healthy) is hidden from a hostile viewer 4 or more spaces away, which has no line of sight to it,
-- and f does not block that viewer's lines.
function T.covertFrom(s, f, viewer)
  if not (T.ability and T.ability(f, 'covert')) or viewer.object or viewer.side==f.side then return false end
  local d = T.distance(s, viewer.id, f.id)
  return d~=nil and d>=4
end
-- Squares that block sight for a line between figures a and b: blocking terrain, and every other figure unless a or b
-- is Massive (Massive: figures do not block line of sight to or from it) or a has Priority Target (figures do not block
-- its line of sight), and but a Covert figure hidden from a.
function T.blockers(s, a, b)
  local out = {}
  local m = s.map
  if not m.blocking then
    m.blocking = {}
    for k,sq in pairs(m.squares) do if sq.terrain=='blocking' then m.blocking[#m.blocking+1] = k end end
  end
  for _,k in ipairs(m.blocking) do out[k] = true end
  if not (T.isMassive(a) or T.isMassive(b) or (T.ability and T.ability(a, 'priority-target')) or a.seeThrough) then
    for _,id in ipairs(s.order) do
      local f = s.figures[id]
      if f.alive and not f.incapacitated and not T.covertFrom(s, f, a) then for _,sq in ipairs(T.squaresOf(f)) do out[key(sq[1], sq[2])] = true end end
    end
  end
  for _,f in ipairs({a, b}) do for _,sq in ipairs(T.squaresOf(f)) do out[key(sq[1], sq[2])] = nil end end
  return out
end

-- The corners of square (x, y) in order round it, each with the diagonal pointing into the square.
local function corners(x, y)
  return {{x-1, y-1, 1, 1}, {x, y-1, -1, 1}, {x, y, -1, -1}, {x-1, y, 1, -1}}
end
T.corners = corners

-- Are figures a and b next to each other? A square of one shares an edge or a corner with a square of the other, the
-- edge not a wall or closed door, the corner not a diagonal intersection of walls and blocking terrain (Adjacent).
-- space, if given, narrows b to that one square (an attack on a large figure targets one of its squares).
function T.adjacent(s, aid, bid, space)
  local a, b = T.thing(s, aid), T.thing(s, bid)
  local bs = {}
  for _,sq in ipairs(T.squaresOf(b)) do
    local k = key(sq[1], sq[2])
    if space==nil or space==k then bs[k] = true end
  end
  for _,sq in ipairs(T.squaresOf(a)) do
    for _,d in ipairs(T.DIRECTIONS) do
      if bs[key(sq[1]+d[1], sq[2]+d[2])] and T.canStep(s, sq[1], sq[2], d[1], d[2], 'sight') then return true end
    end
  end
  return false
end

-- May the two lines from corner p to target corners q and r count together? They must not overlap (p, q and r in one
-- straight line, a line of no length aside), and, by the guide, q and r share an edge of the square (apart is how far
-- apart the two corners are round the square: 1 or 3 for an edge, 2 for opposite corners).
local function pairAllowed(p, q, r, apart)
  if T.RULES.sightCornersShareEdge and apart==2 then return false end
  local ax, ay, bx, by = q[1]-p[1], q[2]-p[2], r[1]-p[1], r[2]-p[2]
  if (ax==0 and ay==0) or (bx==0 and by==0) then return true end
  return ax*by-ay*bx~=0
end

-- Line of sight from figure aid to figure bid (to the one square space of a large target, if given). Returns true and
-- the lines used ({from={x,y}, to={{x,y},{x,y}}}), or false.
function T.sight(s, aid, bid, space)
  if aid==bid then return false end
  local a, b = T.thing(s, aid), T.thing(s, bid)
  -- doorNoBlock (a mission's rule): a closed door next to a figure of that side does not block that figure's sight.
  if s.doorNoBlock and not a.object and s.doorNoBlock[a.side] then
    local shut = {}
    for did,d in pairs(s.doors) do
      if not d.open then
        for _,sq in ipairs(T.squaresOf(a)) do if s.map.doors[did].squares[key(sq[1], sq[2])] then shut[#shut+1] = did; d.open = true break end end
      end
    end
    if #shut>0 then
      s.doorNoBlock[a.side] = nil
      local ok, lines = T.sight(s, aid, bid, space)
      s.doorNoBlock[a.side] = true
      for _,did in ipairs(shut) do s.doors[did].open = false end
      return ok, lines
    end
  end
  if not b.object and T.covertFrom(s, b, a) then return false end
  if T.adjacent(s, aid, bid, space) then return true, {adjacent=true} end
  local blockers = T.blockers(s, a, b)
  local ignore = {}
  for _,f in ipairs({a, b}) do for _,sq in ipairs(T.squaresOf(f)) do ignore[key(sq[1], sq[2])] = true end end
  local cache = {}
  local function clear(p, q)
    local k = table.concat({p[1], p[2], p[3], p[4], q[1], q[2], q[3], q[4]}, ',')
    local v = cache[k]
    if v==nil then v = T.clearLine(s, p[1], p[2], p[3], p[4], q[1], q[2], q[3], q[4], blockers, ignore); cache[k] = v end
    return v
  end
  for _,sa in ipairs(T.squaresOf(a)) do
    for _,p in ipairs(corners(sa[1], sa[2])) do
      for _,sb in ipairs(T.squaresOf(b)) do
        if space==nil or space==key(sb[1], sb[2]) then
          local cs = corners(sb[1], sb[2])
          local ok = {}
          for i,q in ipairs(cs) do ok[i] = clear(p, q) end
          for i=1,3 do for j=i+1,4 do
            if ok[i] and ok[j] and pairAllowed(p, cs[i], cs[j], j-i) then
              return true, {from={p[1], p[2]}, to={{cs[i][1], cs[i][2]}, {cs[j][1], cs[j][2]}}}
            end
          end end
        end
      end
    end
  end
  return false
end

-- Counting spaces from figure aid to figure bid (or to one square space of it): the fewest steps from any of a's
-- squares to any of b's, diagonals included, not counting a's square but counting b's (so adjacent figures are 1
-- apart). By the guide (Counting Spaces), as many movement points as a figure would need, with figures, difficult and
-- impassable terrain costing nothing extra and passable; never through walls, closed doors or blocking terrain, nor
-- diagonally through an intersection of them. A target standing in blocking terrain (a Mobile or Massive figure) can
-- still be counted to. nil when unreachable.
function T.distance(s, aid, bid, space)
  local a, b = T.thing(s, aid), T.thing(s, bid)
  local goal = {}
  for _,sq in ipairs(T.squaresOf(b)) do
    local k = key(sq[1], sq[2])
    if space==nil or space==k then goal[k] = true end
  end
  local dist, queue, head = {}, {}, 1
  for _,sq in ipairs(T.squaresOf(a)) do
    local k = key(sq[1], sq[2])
    if goal[k] then return 0 end
    dist[k] = 0; queue[#queue+1] = sq
  end
  local prep = T.prepared(s)
  while head<=#queue do
    local sq = queue[head]; head = head+1
    local k = key(sq[1], sq[2])
    local d, row, row2 = dist[k], prep.count[k], prep.sight[k]
    for i,dir in ipairs(T.DIRECTIONS) do
      local nx, ny = sq[1]+dir[1], sq[2]+dir[2]
      local nk = key(nx, ny)
      if dist[nk]==nil then
        if goal[nk] and row2 and row2[i] then return d+1 end
        if row and row[i] then dist[nk] = d+1; queue[#queue+1] = {nx, ny} end
      end
    end
  end
  return nil
end

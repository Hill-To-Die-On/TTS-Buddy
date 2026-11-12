-- Imperial Assault tactics: line of sight, adjacency and counting spaces. Pure Lua with no Tabletop Simulator calls,
-- Lua 5.2 compatible. Trust: drafted; the rules are from memory, in our own words, with UNSURE marking our choices.
--
-- LINE OF SIGHT, as we read the game:
--   The attacker picks one corner of a square it stands in and traces two straight lines to two different corners of
--   one of the target's squares; the lines may not overlap (Learn to Play; T.RULES.sightCornersShareEdge brings back
--   the first draft, which wanted two corners on one edge). If both lines are clear, the attacker has line of sight.
--   A line is blocked by:
--   * a wall (or closed door, or the map edge) that it crosses, runs along, or even touches between its two ends,
--     such as grazing the end of a wall;
--   * passing through the inside of a square with blocking terrain or with a figure other than the attacker and the
--     target. Running along the edge of such a square, or touching its corner, does not block, even between two of
--     them (UNSURE, see the README).
--   A line may start or end on a wall: it is then treated as leaving the attacker's square, or arriving in the
--   target's square, from just inside that square's corner, so it is blocked if it would cross the wall there.
--   Difficult and impassable terrain never block sight.
--   Adjacent figures (next to each other with no wall between) always have line of sight.
-- All of this is exact: corners are whole numbers and every test is done with whole-number cross products.
IATactics = IATactics or {}
local T = IATactics
local key = T.key
local cornerEdges = T.cornerEdges

local function sgn(v) if v>0 then return 1 elseif v<0 then return -1 end return 0 end
local function cross(ax, ay, bx, by) return ax*by-ay*bx end
local function orient(ax, ay, bx, by, cx, cy) return sgn(cross(bx-ax, by-ay, cx-ax, cy-ay)) end
local function sightWall(s, id) return T.prepared(s).wallSet[id]==true end

-- A line leaving corner (px, py) in direction (dx, dy), from just inside the square that lies in diagonal direction
-- (ux, uy) from that corner: does it cross or run along a wall that meets this corner? Worked out by moving the start
-- a tiny distance e into the square: the line e*u + t*d meets the wall e' = s*r at t = e(u x r)/(r x d) and
-- s = e(u x d)/(r x d); it is a hit when t > 0 and s >= 0.
local function endBlocked(prep, px, py, ux, uy, dx, dy)
  for _,r in ipairs(prep.cornerWalls[key(px, py)] or {}) do
    local rx, ry = r[1], r[2]
    local rd = cross(rx, ry, dx, dy)
    if rd==0 then
      if rx*dx+ry*dy>0 then return true end -- straight along the wall
    else
      local ur, ud = cross(ux, uy, rx, ry), cross(ux, uy, dx, dy)
      if sgn(ur)==sgn(rd) and (ud==0 or sgn(ud)==sgn(rd)) then return true end
    end
  end
  return false
end
local XY = {}
local function xyOf(k)
  local p = XY[k]
  if not p then local x, y = k:match('^(%-?%d+),(%-?%d+)$'); p = {tonumber(x), tonumber(y)}; XY[k] = p end
  return p
end

-- Does segment P-Q meet wall segment A-B anywhere other than at P or Q? Running along it counts.
local function hitsWall(px, py, qx, qy, ax, ay, bx, by)
  local o1, o2 = orient(px, py, qx, qy, ax, ay), orient(px, py, qx, qy, bx, by)
  if o1==0 and o2==0 then
    local lo, hi
    if ax==bx then lo, hi = math.max(math.min(py, qy), math.min(ay, by)), math.min(math.max(py, qy), math.max(ay, by))
    else lo, hi = math.max(math.min(px, qx), math.min(ax, bx)), math.min(math.max(px, qx), math.max(ax, bx)) end
    return hi>lo
  end
  local o3, o4 = orient(ax, ay, bx, by, px, py), orient(ax, ay, bx, by, qx, qy)
  if o1*o2>0 or o3*o4>0 then return false end
  if o3==0 or o4==0 then return false end -- meets the wall only at one end of the line; endBlocked decides that
  return true
end

-- Does segment P-Q pass through the open inside of square (x, y), which spans corners (x-1, y-1) to (x, y)? Each axis
-- limits t (0 <= t <= 1 along the line) to an open interval; the line is inside when the intervals overlap.
-- Bounds are fractions n/d with d > 0, compared by cross-multiplying.
local function crossesSquare(px, py, qx, qy, x, y)
  local loN, loD, hiN, hiD = 0, 1, 1, 1
  local function limit(p, d, lo, hi)
    if d==0 then return p>lo and p<hi end
    local enterN, exitN, den
    if d>0 then enterN, exitN, den = lo-p, hi-p, d else enterN, exitN, den = p-hi, p-lo, -d end
    if enterN*loD>loN*den then loN, loD = enterN, den end
    if exitN*hiD<hiN*den then hiN, hiD = exitN, den end
    return true
  end
  if not limit(px, qx-px, x-1, x) then return false end
  if not limit(py, qy-py, y-1, y) then return false end
  return loN*hiD<hiN*loD
end

-- The same question, quicker, for a wall that is one grid edge {ax, ay, bx, by} (ax <= bx, ay <= by): where does the
-- line cross the wall's grid line, and is that point on the wall? Meeting it at P or Q is left to endBlocked; running
-- along it blocks. Only called when the wall is inside the line's bounding box.
local function wallHit(px, py, qx, qy, w)
  local dx, dy = qx-px, qy-py
  if w[1]==w[3] then
    local c = w[1]
    if dx==0 then return px==c and math.min(math.max(py, qy), w[4])>math.max(math.min(py, qy), w[2]) end
    if c==px or c==qx then return false end
    local n = py*dx+dy*(c-px) -- the crossing's y, times dx
    if dx>0 then return n>=w[2]*dx and n<=w[4]*dx end
    return n<=w[2]*dx and n>=w[4]*dx
  end
  local c = w[2]
  if dy==0 then return py==c and math.min(math.max(px, qx), w[3])>math.max(math.min(px, qx), w[1]) end
  if c==py or c==qy then return false end
  local n = px*dy+dx*(c-py) -- the crossing's x, times dy
  if dy>0 then return n>=w[1]*dy and n<=w[3]*dy end
  return n<=w[1]*dy and n>=w[3]*dy
end
-- Both, for the tests that check one against the other.
T.wallHitReference = function(px, py, qx, qy, w) return hitsWall(px, py, qx, qy, w[1], w[2], w[3], w[4]) end
T.wallHit = wallHit

-- Is the line from corner P to corner Q clear? (ux, uy) and (vx, vy) point diagonally from P into the attacker's
-- square and from Q into the target's square. blockers is a set of square keys that block (blocking terrain and
-- figures other than the attacker and target).
function T.clearLine(s, px, py, ux, uy, qx, qy, vx, vy, blockers)
  if px==qx and py==qy then
    -- The two squares meet at this corner. Diagonally opposite: any wall touching the corner blocks. Side by side:
    -- only a wall on the edge they share.
    if ux==-vx and uy==-vy then
      for _,e in ipairs(cornerEdges(px, py)) do if sightWall(s, e[1]) then return false end end
      return true
    end
    local rx, ry = (ux+vx)/2, (uy+vy)/2
    for _,e in ipairs(cornerEdges(px, py)) do if e[2]==rx and e[3]==ry then return not sightWall(s, e[1]) end end
    return true
  end
  local prep = T.prepared(s)
  local dx, dy = qx-px, qy-py
  if endBlocked(prep, px, py, ux, uy, dx, dy) or endBlocked(prep, qx, qy, vx, vy, -dx, -dy) then return false end
  local x0, x1, y0, y1 = math.min(px, qx), math.max(px, qx), math.min(py, qy), math.max(py, qy)
  for _,w in ipairs(prep.walls) do
    if w[3]>=x0 and w[1]<=x1 and w[4]>=y0 and w[2]<=y1 and wallHit(px, py, qx, qy, w) then return false end
  end
  for k in pairs(blockers) do
    local p = xyOf(k)
    local x, y = p[1], p[2]
    if x>x0 and x<=x1 and y>y0 and y<=y1 and crossesSquare(px, py, qx, qy, x, y) then return false end
  end
  return true
end

-- Squares that block sight for a line between figures a and b.
function T.blockers(s, a, b)
  local out = {}
  local m = s.map
  if not m.blocking then
    m.blocking = {}
    for k,sq in pairs(m.squares) do if sq.terrain=='blocking' then m.blocking[#m.blocking+1] = k end end
  end
  for _,k in ipairs(m.blocking) do out[k] = true end
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    if f.alive then for _,sq in ipairs(T.squaresOf(f)) do out[key(sq[1], sq[2])] = true end end
  end
  for _,f in ipairs({a, b}) do for _,sq in ipairs(T.squaresOf(f)) do out[key(sq[1], sq[2])] = nil end end
  return out
end

-- The corners of square (x, y) in order round it, each with the diagonal pointing into the square.
local function corners(x, y)
  return {{x-1, y-1, 1, 1}, {x, y-1, -1, 1}, {x, y, -1, -1}, {x-1, y, 1, -1}}
end
T.corners = corners

-- Are figures a and b next to each other: a square of one touching a square of the other, with no wall between
-- (and, diagonally, no wall touching the corner they share)?
function T.adjacent(s, aid, bid)
  local a, b = s.figures[aid], s.figures[bid]
  local bs = {}
  for _,sq in ipairs(T.squaresOf(b)) do bs[key(sq[1], sq[2])] = true end
  for _,sq in ipairs(T.squaresOf(a)) do
    for _,d in ipairs(T.DIRECTIONS) do
      if bs[key(sq[1]+d[1], sq[2]+d[2])] and T.canStep(s, sq[1], sq[2], d[1], d[2], 'sight') then return true end
    end
  end
  return false
end

-- May the two lines from corner p to target corners q and r count together? They must not overlap (p, q and r in one
-- straight line, a line of no length aside), and under the first draft's reading q and r must share an edge (apart
-- is how far apart the two corners are round the square: 1 or 3 for an edge, 2 for opposite corners).
local function pairAllowed(p, q, r, apart)
  if T.RULES.sightCornersShareEdge and apart==2 then return false end
  local ax, ay, bx, by = q[1]-p[1], q[2]-p[2], r[1]-p[1], r[2]-p[2]
  if (ax==0 and ay==0) or (bx==0 and by==0) then return true end
  return ax*by-ay*bx~=0
end

-- Line of sight from figure aid to figure bid. Returns true and the lines used ({from={x,y}, to={{x,y},{x,y}}}),
-- or false.
function T.sight(s, aid, bid)
  if aid==bid then return false end
  local a, b = s.figures[aid], s.figures[bid]
  if T.adjacent(s, aid, bid) then return true, {adjacent=true} end
  local blockers = T.blockers(s, a, b)
  local cache = {}
  local function clear(p, q)
    local k = table.concat({p[1], p[2], p[3], p[4], q[1], q[2], q[3], q[4]}, ',')
    local v = cache[k]
    if v==nil then v = T.clearLine(s, p[1], p[2], p[3], p[4], q[1], q[2], q[3], q[4], blockers); cache[k] = v end
    return v
  end
  for _,sa in ipairs(T.squaresOf(a)) do
    for _,p in ipairs(corners(sa[1], sa[2])) do
      for _,sb in ipairs(T.squaresOf(b)) do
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
  return false
end

-- Counting spaces from figure aid to figure bid: the fewest steps from any of a's squares to any of b's, diagonals
-- included, not counting a's square but counting b's (so adjacent figures are 1 apart). As a figure would move (G1):
-- walls, closed doors and blocking terrain stop the count, and so do diagonals past them (M6); figures, difficult and
-- impassable terrain and impassable edges do not (UNSURE for the impassable ones). nil when unreachable.
function T.distance(s, aid, bid)
  local a, b = s.figures[aid], s.figures[bid]
  local goal = {}
  for _,sq in ipairs(T.squaresOf(b)) do goal[key(sq[1], sq[2])] = true end
  local dist, queue, head = {}, {}, 1
  for _,sq in ipairs(T.squaresOf(a)) do
    local k = key(sq[1], sq[2])
    if goal[k] then return 0 end
    dist[k] = 0; queue[#queue+1] = sq
  end
  local prep = T.prepared(s).count
  while head<=#queue do
    local sq = queue[head]; head = head+1
    local k = key(sq[1], sq[2])
    local d, row = dist[k], prep[k]
    for i,dir in ipairs(T.DIRECTIONS) do
      local nx, ny = sq[1]+dir[1], sq[2]+dir[2]
      local nk = key(nx, ny)
      if dist[nk]==nil and row[i] then
        if goal[nk] then return d+1 end
        dist[nk] = d+1; queue[#queue+1] = {nx, ny}
      end
    end
  end
  return nil
end

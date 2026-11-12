-- Imperial Assault tactics: line of sight and counting spaces, with many small hand-worked positions.
-- Squares are (x, y) from (1, 1) at the top left; square (x, y) spans corners (x-1, y-1) to (x, y).
-- For single lines, (ux, uy) points from the start corner diagonally into the attacker's square and (vx, vy) from the
-- end corner into the target's square.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function grunt(size) return {name='Grunt', health=5, speed=4, defence={'black'}, attack={type='ranged', dice={'blue'}}, size=size} end
local function open(w, h) local rows = {} for i=1,h do rows[i] = string.rep('.', w) end return {rows=rows} end
local function game(map, figures) return T.new{map=map, figures=figures or {}} end
local function fig(id, side, x, y, size) return {id=id, side=side, at={x,y}, unit=grunt(size)} end
local function set(...) local t = {} for _,k in ipairs({...}) do t[k] = true end return t end
local function line(s, p, u, q, v, blockers) return T.clearLine(s, p[1], p[2], u[1], u[2], q[1], q[2], v[1], v[2], blockers or {}) end
-- Sight from 'a' (at a) to 'b' (at b), with any other figures standing in the way.
local function sees(map, a, b, others, sizes)
  sizes = sizes or {}
  local figures = {fig('a','rebel',a[1],a[2],sizes.a), fig('b','imperial',b[1],b[2],sizes.b)}
  for i,o in ipairs(others or {}) do figures[#figures+1] = fig('o'..i,'imperial',o[1],o[2]) end
  local s = game(map, figures)
  return (T.sight(s, 'a', 'b')), s
end
local SE, SW, NE, NW = {-1,-1}, {1,-1}, {-1,1}, {1,1} -- the diagonal into a square from its SE, SW, NE and NW corner

-- Single lines -------------------------------------------------------------------------------------------------
do
  -- A 6 by 6 room with a wall down corner column 3 from row 0 to row 2: edges (3,0)-(3,1) and (3,1)-(3,2).
  local s = game({rows=open(6,6).rows, walls={'3,1 E', '3,2 E'}})
  eq(line(s, {1,1}, SE, {5,1}, NW), false, 'straight through the wall')
  eq(line(s, {1,3}, SE, {5,1}, NW), false, 'grazing the end of the wall at (3,2)')
  eq(line(s, {1,4}, SE, {5,2}, NW), true, 'passing below the end of the wall')
  eq(line(s, {3,4}, SE, {3,0}, NW), false, 'running along the wall')
  eq(line(s, {3,1}, SE, {0,4}, SW), true, 'starting on the wall, heading away on the attacker\'s side')
  eq(line(s, {3,1}, SE, {6,4}, SE), false, 'starting on the wall, heading through the corner to the far side')
  eq(line(s, {3,1}, NE, {6,0}, NE), false, 'starting on the wall from the square below, heading up and over it')
  eq(line(s, {3,2}, NE, {0,5}, SW), true, 'starting on the wall end, heading away')
  eq(line(s, {3,2}, NE, {6,5}, SE), true, 'from the square below the wall end, round the end and away')
  eq(line(s, {4,1}, NW, {6,5}, SE), true, 'on the far side, starting beside the wall')
end
do -- figures and blocking terrain block only their inside
  local s = game(open(6,6))
  eq(line(s, {0,4}, SW, {4,0}, NE, set('3,3')), true, 'touching the corner of a figure\'s square')
  eq(line(s, {0,4}, SW, {4,0}, NE, set('2,3')), false, 'through the inside of a figure\'s square')
  eq(line(s, {0,2}, NW, {6,2}, NE, set('3,2', '3,3')), true, 'along the edge between two figures (UNSURE)')
  eq(line(s, {0,2}, NW, {6,3}, NE, set('3,3')), false, 'a shallow line through a figure')
  eq(line(s, {1,4}, SE, {5,0}, NE, set('3,2', '4,3')), true, 'between two figures that touch at a corner, through that corner')
  eq(line(s, {1,0}, NE, {5,4}, SE, set('3,2', '4,3')), false, 'through the same corner the other way, inside both')
  eq(line(s, {0,0}, NW, {6,6}, SE, set('4,4')), false, 'corner to corner through a square\'s diagonal')
  eq(line(s, {0,0}, NW, {6,6}, SE, set('4,3', '3,4')), true, 'corner to corner past two squares touching the diagonal')
  eq(line(s, {2,2}, SE, {2,2}, NW), true, 'two squares meeting at a corner, no walls')
end
do -- a wall corner touching a corner-to-corner line
  local s = game({rows=open(4,4).rows, walls={'2,1 E', '2,2 E'}}) -- wall ends at corner (2,2)
  eq(line(s, {0,4}, SW, {4,0}, NE), false, 'the diagonal passes the wall end exactly')
  eq(line(s, {2,2}, NE, {2,2}, SW), false, 'squares (2,3) and (3,2) meet diagonally at the end of the wall')
end

do -- the quick wall test agrees with the general segment test for every line and wall edge on a 4 by 4 grid
  local checked = 0
  for px=0,4 do for py=0,4 do for qx=0,4 do for qy=0,4 do
    if px~=qx or py~=qy then
      local x0, x1, y0, y1 = math.min(px, qx), math.max(px, qx), math.min(py, qy), math.max(py, qy)
      for c=0,4 do for e=1,4 do
        for _,w in ipairs({{c, e-1, c, e}, {e-1, c, e, c}}) do
          if w[3]>=x0 and w[1]<=x1 and w[4]>=y0 and w[2]<=y1 then
            eq(T.wallHit(px, py, qx, qy, w), T.wallHitReference(px, py, qx, qy, w),
              'line '..px..','..py..' to '..qx..','..qy..' against wall '..table.concat(w, ','))
            checked = checked+1
          end
        end
      end end
    end
  end end end end
  eq(checked>3000, true, 'many cases checked ('..checked..')')
  print("quick and general wall tests agree in "..checked.." cases")
end

-- Whole figures ------------------------------------------------------------------------------------------------
do -- an open room
  eq(sees(open(6,6), {1,1}, {6,6}), true)
  eq(sees(open(6,3), {1,1}, {6,1}), true, 'along a wall, other lines are clear')
end
do -- a wall right across
  eq(sees({rows=open(6,3).rows, walls={'3,1 E', '3,2 E', '3,3 E'}}, {1,2}, {6,2}), false)
end
do -- one figure straight in between blocks: the only clear lines run along its edge, from one corner to two corners
   -- on the same grid line, and such lines overlap (Learn to Play). The first draft let them count.
  eq(sees(open(6,6), {1,3}, {6,3}, {{3,3}}), false)
  eq(sees(open(6,6), {1,3}, {6,3}, {{3,2}, {3,3}, {3,4}}), false, 'nor do three in a column leave a way between them')
  eq(sees(open(6,6), {1,3}, {6,4}, {{3,3}}), true, 'one row over, the lines pass along its edge without overlapping')
end
do -- the two lines may go to opposite corners of the target square (Learn to Play: any two different corners). With
   -- figures on 3,2 and 3,4, only the target's opposite corners are both in clear view from 1,1.
  eq(sees(open(6,6), {1,1}, {5,4}, {{3,2}, {3,4}}), true, 'opposite corners')
  T.RULES.sightCornersShareEdge = true
  eq(sees(open(6,6), {1,1}, {5,4}, {{3,2}, {3,4}}), false, 'the first draft wanted two corners on one edge')
  T.RULES.sightCornersShareEdge = false
end
do -- a corridor one square wide
  local corridor = open(6,1)
  eq(sees(corridor, {1,1}, {6,1}), true)
  eq(sees(corridor, {1,1}, {6,1}, {{3,1}}), false, 'a figure in the corridor')
  eq(sees({rows={'..b...'}}, {1,1}, {6,1}), false, 'blocking terrain')
  eq(sees({rows={'..d...'}}, {1,1}, {6,1}), true, 'difficult terrain')
  eq(sees({rows={'..x...'}}, {1,1}, {6,1}), true, 'an impassable space')
  eq(sees({rows=corridor.rows, impassable={'3,1 E'}}, {1,1}, {6,1}), true, 'an impassable edge')
  local closed, s = sees({rows=corridor.rows, doors={{id='d', at='3,1 E'}}}, {1,1}, {6,1})
  eq(closed, false, 'a closed door')
  s.doors.d.open = true
  eq(T.sight(s, 'a', 'b'), true, 'an open door')
end
do -- round the inside corner of an L-shaped room
  local L = {rows={'...###', '...###', '...###', '......', '......', '......'}}
  eq(sees(L, {1,1}, {6,4}), false, 'too far round the corner')
  local ok, s = sees(L, {1,1}, {4,4})
  eq(ok, true, 'the west edge of (4,4) is in view from the attacker\'s bottom-left corner')
  local _, how = T.sight(s, 'a', 'b')
  eq(how.from[1], 0); eq(how.from[2], 1)
  eq(sees(L, {3,1}, {4,4}), false, 'from beside the wall, straight down: every line to (4,4) crosses the wall or its corner')
  ok, s = sees(L, {3,3}, {4,4})
  eq(ok, true, 'diagonally across the corner of the wall: lines past the open square (3,4) reach its west edge')
  eq(T.adjacent(s, 'a', 'b'), false, 'but they are not adjacent')
  eq(sees(L, {3,3}, {4,5}), true, 'one row lower')
end
do -- adjacency: a wall between neighbours stops sight; nothing else between neighbours does
  local w = {rows={'..'}, walls={'1,1 E'}}
  local ok, s = sees(w, {1,1}, {2,1})
  eq(ok, false, 'a wall between'); eq(T.adjacent(s, 'a', 'b'), false); eq(T.distance(s, 'a', 'b'), nil, 'no way round')
  local d = {rows={'..','..'}, walls={'1,1 E'}}
  ok, s = sees(d, {1,2}, {2,1})
  eq(ok, true, 'diagonal neighbours across the end of a wall see each other through the open square (2,2)')
  eq(T.adjacent(s, 'a', 'b'), false, 'but are not adjacent')
  local _, how = T.sight(s, 'a', 'b'); eq(how.from[1], 1); eq(how.from[2], 2)
  eq(sees({rows={'..','.b'}, walls={'1,1 E'}}, {1,2}, {2,1}), false, 'with that square blocked, nothing is left'); eq(T.distance(s, 'a', 'b'), 2)
  ok, s = sees(open(2,2), {1,2}, {2,1}, {{1,1}, {2,2}})
  eq(ok, true, 'diagonal neighbours with figures on both other squares'); eq(T.adjacent(s, 'a', 'b'), true); eq(T.distance(s, 'a', 'b'), 1)
  ok, s = sees({rows={'.b','..'}}, {1,1}, {2,2})
  eq(ok, true, 'diagonal neighbours past blocking terrain')
end
do -- large figures
  local m = {rows=open(6,4).rows, walls={'3,1 E', '3,2 E'}}
  local ok, s = sees(m, {1,3}, {5,1}, nil, {b={2,2}})
  eq(ok, true, 'the lower squares of a 2x2 target are in view below the wall')
  eq(T.distance(s, 'a', 'b'), 4)
  eq(sees(m, {1,1}, {5,1}, nil, {b={2,2}}), false, 'all of it is behind the wall')
  ok, s = sees(open(6,6), {1,1}, {3,1}, nil, {a={2,2}})
  eq(T.adjacent(s, 'a', 'b'), true, 'a 2x2 figure is next to anything touching any of its squares')
  eq(sees(open(6,1), {1,1}, {5,1}, {{4,1}}, {a={2,1}}), false, 'a 2x1 figure in a corridor is still blocked by a figure')
end

-- Counting spaces ----------------------------------------------------------------------------------------------
do
  local _, s = sees(open(7,7), {1,1}, {4,7}); eq(T.distance(s, 'a', 'b'), 6, 'diagonals count as one')
  _, s = sees({rows=open(5,3).rows, walls={'2,1 E', '2,2 E'}}, {2,1}, {3,1}); eq(T.distance(s, 'a', 'b'), 5, 'round the end of a wall')
  _, s = sees(open(5,1), {1,1}, {5,1}, {{3,1}}); eq(T.distance(s, 'a', 'b'), 4, 'figures do not stop the count')
  _, s = sees({rows={'..b..'}}, {1,1}, {5,1}); eq(T.distance(s, 'a', 'b'), nil, 'blocking terrain stops the count (G1)')
  _, s = sees({rows={'..b..', '.....'}}, {1,1}, {5,1}); eq(T.distance(s, 'a', 'b'), 4, 'so it goes round, and not diagonally past it')
  _, s = sees({rows={'..x..'}}, {1,1}, {5,1}); eq(T.distance(s, 'a', 'b'), 4, 'impassable terrain does not (UNSURE)')
  _, s = sees(open(6,2), {1,1}, {4,1}, nil, {b={2,2}}); eq(T.distance(s, 'a', 'b'), 3, 'to the nearest square of a large figure')
  _, s = sees({rows=open(5,1).rows, doors={{id='d', at='2,1 E'}}}, {1,1}, {5,1})
  eq(T.distance(s, 'a', 'b'), nil, 'a closed door')
  s.doors.d.open = true; eq(T.distance(s, 'a', 'b'), 4, 'an open door')
end

print('Imperial Assault line of sight tests passed')

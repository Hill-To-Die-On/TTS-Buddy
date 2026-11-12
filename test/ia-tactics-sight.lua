-- Imperial Assault tactics: line of sight, adjacency and counting spaces, against the Rules Reference Guide and its
-- appendix of examples (numbered as there), with many small hand-worked positions.
-- Squares are (x, y) from (1, 1) at the top left; square (x, y) spans corners (x-1, y-1) to (x, y).
-- For single lines, (ux, uy) points from the start corner diagonally into the attacker's square and (vx, vy) from the
-- end corner into the target's square.
dofile('tts/imperial-assault/maps/map.lua')
for _,f in ipairs({'dice','units','map','sight','rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
local T = IATactics
local function eq(a,b,label) if a~=b then error((label or 'value')..': '..tostring(a)..' ~= '..tostring(b), 2) end end
local function grunt(size, keywords) return {name='Grunt', health=5, speed=4, defence={'black'}, attack={type='ranged', dice={'blue'}}, size=size, keywords=keywords} end
local function open(w, h) local rows = {} for i=1,h do rows[i] = string.rep('.', w) end return {rows=rows} end
local function game(map, figures) return T.new{map=map, figures=figures or {}} end
local function fig(id, side, x, y, size, keywords) return {id=id, side=side, at={x,y}, unit=grunt(size, keywords)} end
local function set(...) local t = {} for _,k in ipairs({...}) do t[k] = true end return t end
local function line(s, p, u, q, v, blockers) return T.clearLine(s, p[1], p[2], u[1], u[2], q[1], q[2], v[1], v[2], blockers or {}) end
-- Sight from 'a' (at a) to 'b' (at b), with any other figures standing in the way.
local function sees(map, a, b, others, sizes, keywords)
  sizes, keywords = sizes or {}, keywords or {}
  local figures = {fig('a','rebel',a[1],a[2],sizes.a,keywords.a), fig('b','imperial',b[1],b[2],sizes.b,keywords.b)}
  for i,o in ipairs(others or {}) do figures[#figures+1] = fig('o'..i,'imperial',o[1],o[2]) end
  local s = game(map, figures)
  return (T.sight(s, 'a', 'b')), s
end
local SE, SW, NE, NW = {-1,-1}, {1,-1}, {-1,1}, {1,1} -- the diagonal into a square from its SE, SW, NE and NW corner

-- Single lines -------------------------------------------------------------------------------------------------
do
  -- A 6 by 6 room with a wall down corner column 3 from row 0 to row 2: edges (3,0)-(3,1) and (3,1)-(3,2).
  local s = game({rows=open(6,6).rows, walls={'3,1 E', '3,2 E'}})
  eq(line(s, {1,1}, SE, {5,1}, NW), false, 'through the wall, at the corner where its two edges meet')
  eq(line(s, {1,0}, NE, {5,2}, NW), false, 'through the middle of a wall edge')
  eq(line(s, {1,3}, SE, {5,1}, NW), true, 'past the end of the wall at (3,2) (example 10: along the corner of a wall)')
  eq(line(s, {1,4}, SE, {5,2}, NW), true, 'passing below the end of the wall')
  eq(line(s, {3,4}, SE, {3,1}, NW), true, 'along the wall (example 8)')
  eq(line(s, {3,4}, SE, {3,0}, NW), true, 'along the wall to where it meets the map edge, arriving on the target\'s side')
  eq(line(s, {3,1}, SE, {0,4}, SW), true, 'from a corner in the middle of the wall, away on the attacker\'s side')
  eq(line(s, {3,1}, SE, {6,4}, SE), false, 'from a corner in the middle of the wall, over to the far side')
  eq(line(s, {3,1}, NE, {6,0}, NE), false, 'from the square below, up and over the wall')
  eq(line(s, {3,2}, NE, {0,5}, SW), true, 'from the end of the wall, away')
  eq(line(s, {3,2}, NE, {6,5}, SE), true, 'from the end of the wall, round it to the far side (example 6)')
  eq(line(s, {4,1}, NW, {6,5}, SE), true, 'to a corner on the map edge, from the target\'s side')
  eq(line(s, {1,2}, NW, {3,1}, SW), false, 'to a corner in the middle of the wall from the far side (example 3)')
  eq(line(s, {5,2}, NW, {3,1}, SW), true, 'to the same corner from the target\'s side')
end
do -- figures and blocking terrain block only their inside; at a corner, figures never combine (example 17)
  local s = game(open(6,6))
  eq(line(s, {0,4}, SW, {4,0}, NE, set('3,3')), true, 'touching the corner of a figure\'s square')
  eq(line(s, {0,4}, SW, {4,0}, NE, set('2,3')), false, 'through the inside of a figure\'s square')
  eq(line(s, {0,2}, NW, {6,2}, NE, set('3,2', '3,3')), true, 'along the edge between two figures')
  eq(line(s, {0,2}, NW, {6,3}, NE, set('3,3')), false, 'a shallow line through a figure')
  eq(line(s, {1,4}, SE, {5,0}, NE, set('3,2', '4,3')), true, 'between two figures that touch at a corner (example 17)')
  eq(line(s, {1,0}, NE, {5,4}, SE, set('3,2', '4,3')), false, 'through the same corner the other way, inside both')
  eq(line(s, {0,0}, NW, {6,6}, SE, set('4,4')), false, 'corner to corner through a square\'s diagonal')
  eq(line(s, {0,0}, NW, {6,6}, SE, set('4,3', '3,4')), true, 'corner to corner past two squares touching the diagonal')
  eq(line(s, {2,2}, SE, {2,2}, NW), true, 'two squares meeting at a corner, no walls')
end
do -- blocking terrain counts at corners like a wall (examples 11 and 16)
  local s = game({rows={'......', '..b...', '...b..', '......'}})
  eq(line(s, {0,4}, SW, {4,0}, NE), true, 'touching the corner of one blocked square (example 11)')
  eq(line(s, {1,4}, SE, {5,0}, NE), false, 'between two blocked squares that touch at a corner (example 16)')
  local w = game({rows={'......', '......', '...b..', '......'}, walls={'2,1 E', '2,2 E'}}) -- wall ending at (2,2), block below-right of (3,2)
  eq(line(w, {0,4}, SW, {4,0}, NE), true, 'past the end of a wall with nothing on the other side')
  eq(line(w, {1,4}, SE, {4,0}, NE), true, 'a line clear of both')
  local x = game({rows={'......', '......', '..b...', '......'}, walls={'2,1 E', '2,2 E'}}) -- block at 3,3, below-right of (2,2)
  eq(line(x, {0,4}, SW, {4,0}, NE), false, 'past a wall end with a blocked square across it: a diagonal intersection (example 16)')
end
do -- a wall corner touching a corner-to-corner line
  local s = game({rows=open(4,4).rows, walls={'2,1 E', '2,2 E'}}) -- wall ends at corner (2,2)
  eq(line(s, {0,4}, SW, {4,0}, NE), true, 'the diagonal passes the end of a single wall')
  eq(line(s, {2,2}, NE, {2,2}, SW), true, 'squares (2,3) and (3,2) meet diagonally at the end of a single wall')
  local L = game({rows=open(4,4).rows, walls={'2,1 E', '2,2 E', '3,2 S', '4,2 S'}}) -- walls meeting at (2,2): an L
  eq(line(L, {0,4}, SW, {4,0}, NE), false, 'through the corner where two walls meet (example 16)')
  eq(line(L, {2,2}, NE, {2,2}, SW), false, 'diagonal neighbours across that corner')
  eq(line(L, {0,0}, NW, {4,4}, SE), true, 'the other diagonal passes outside the L, both walls on one side')
end

do -- the quick wall test agrees with the general crossing test for every line and wall edge on a 4 by 4 grid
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
  eq(sees(open(6,3), {1,1}, {6,1}), true, 'along the map edge')
end
do -- a wall right across
  eq(sees({rows=open(6,3).rows, walls={'3,1 E', '3,2 E', '3,3 E'}}, {1,2}, {6,2}), false)
end
do -- one figure straight in between blocks: lines along its edge to two corners on one grid line overlap (example 4)
  eq(sees(open(6,6), {1,3}, {6,3}, {{3,3}}), false)
  eq(sees(open(6,6), {1,3}, {6,3}, {{3,2}, {3,3}, {3,4}}), false, 'nor do three in a column leave a way between them')
  eq(sees(open(6,6), {1,3}, {6,4}, {{3,3}}), true, 'one row over, the lines pass along its edge without overlapping')
end
do -- the two target corners must share an edge (Line of Sight); the Learn to Play draft's any-two-corners reading is
   -- still behind T.RULES.sightCornersShareEdge = false. With figures on 3,2 and 3,4, only the target's opposite
   -- corners are both in clear view from 1,1.
  eq(sees(open(6,6), {1,1}, {5,4}, {{3,2}, {3,4}}), false, 'opposite corners do not count')
  T.RULES.sightCornersShareEdge = false
  eq(sees(open(6,6), {1,1}, {5,4}, {{3,2}, {3,4}}), true, 'the draft reading')
  T.RULES.sightCornersShareEdge = true
end
do -- a corridor one square wide (every corner of both figures is on the map edge)
  local corridor = open(6,1)
  eq(sees(corridor, {1,1}, {6,1}), true)
  eq(sees(corridor, {1,1}, {6,1}, {{3,1}}), false, 'a figure in the corridor')
  eq(sees({rows={'..b...'}}, {1,1}, {6,1}), false, 'blocking terrain')
  eq(sees({rows={'..d...'}}, {1,1}, {6,1}), true, 'difficult terrain')
  eq(sees({rows={'..x...'}}, {1,1}, {6,1}), true, 'an impassable space')
  eq(sees({rows=corridor.rows, impassable={'3,1 E'}}, {1,1}, {6,1}), true, 'an impassable edge')
  local closed, s = sees({rows=corridor.rows, doors={{id='d', at='3,1 E'}}}, {1,1}, {6,1})
  eq(closed, false, 'a closed door (example 12)')
  s.doors.d.open = true
  eq(T.sight(s, 'a', 'b'), true, 'an open door')
end
do -- round the inside corner of an L-shaped room
  local L = {rows={'...###', '...###', '...###', '......', '......', '......'}}
  eq(sees(L, {1,1}, {6,4}), false, 'too far round the corner')
  local ok, s = sees(L, {1,1}, {4,4})
  eq(ok, true, 'into the corner square')
  local _, how = T.sight(s, 'a', 'b')
  eq(how.from[1], 0); eq(how.from[2], 0)
  eq(sees(L, {3,1}, {4,4}), true, 'from beside the wall, down along it and round the corner into the target\'s square')
  ok, s = sees(L, {3,3}, {4,4})
  eq(ok, true, 'diagonally across the room\'s inside corner')
  eq(T.adjacent(s, 'a', 'b'), true, 'and adjacent: the void and its walls lie on one side of the diagonal only')
  eq(sees(L, {3,3}, {4,5}), true, 'one row lower')
end
do -- adjacency (Adjacent): an edge that is a wall or closed door separates; a diagonal intersection of walls and
   -- blocking terrain separates; the end of one wall, or one blocked square, or figures, do not
  local w = {rows={'..'}, walls={'1,1 E'}}
  local ok, s = sees(w, {1,1}, {2,1})
  eq(ok, false, 'a wall between, the full height of the map'); eq(T.adjacent(s, 'a', 'b'), false); eq(T.distance(s, 'a', 'b'), nil, 'no way round')
  local d = {rows={'..','..'}, walls={'1,1 E'}}
  ok, s = sees(d, {1,2}, {2,1})
  eq(ok, true, 'diagonal neighbours past the end of a single wall'); eq(T.adjacent(s, 'a', 'b'), true); eq(T.distance(s, 'a', 'b'), 1)
  ok, s = sees({rows={'..','.b'}, walls={'1,1 E'}}, {1,2}, {2,1})
  eq(ok, false, 'with a blocked square across from the wall: a diagonal intersection')
  eq(T.adjacent(s, 'a', 'b'), false); eq(T.distance(s, 'a', 'b'), nil)
  ok, s = sees(open(2,2), {1,2}, {2,1}, {{1,1}, {2,2}})
  eq(ok, true, 'diagonal neighbours with figures on both other squares'); eq(T.adjacent(s, 'a', 'b'), true); eq(T.distance(s, 'a', 'b'), 1)
  ok, s = sees({rows={'.b','..'}}, {1,1}, {2,2})
  eq(ok, true, 'diagonal neighbours past blocking terrain'); eq(T.adjacent(s, 'a', 'b'), true)
  ok, s = sees({rows={'..','..'}, walls={'1,1 E'}}, {1,2}, {2,1}, {{2,2}})
  eq(T.adjacent(s, 'a', 'b'), true, 'a figure across from the wall does not make an intersection (example 17)')
end
do -- example 6: side by side with a wall on the edge between them that ends at their lower corner: each sees the
   -- other, but they are not adjacent (so no melee attack without Reach)
  local m = {rows={'....', '....'}, walls={'2,1 E'}}
  local ok, s = sees(m, {2,1}, {3,1})
  eq(ok, true, 'left to right'); eq(T.adjacent(s, 'a', 'b'), false, 'not adjacent')
  eq(sees(m, {3,1}, {2,1}), true, 'right to left')
end
do -- examples 2 and 3: sight is not always two-way. The figure beside the end of the wall leans out and sees the one
   -- further off; that one cannot trace lines back past the wall
  local m = {rows={'....', '....'}, walls={'2,1 E'}}
  eq(sees(m, {2,1}, {4,1}), true, 'from beside the wall')
  eq(sees(m, {4,1}, {2,1}), false, 'back again')
end
do -- large figures
  local m = {rows=open(6,4).rows, walls={'3,1 E', '3,2 E'}}
  local ok, s = sees(m, {1,3}, {5,1}, nil, {b={2,2}})
  eq(ok, true, 'the lower squares of a 2x2 target are in view below the wall')
  eq(T.distance(s, 'a', 'b'), 4)
  eq(T.sight(s, 'a', 'b', '5,1'), false, 'targeting its top-left square, that square is behind the wall')
  eq(T.sight(s, 'a', 'b', '5,2'), true, 'its lower-left square is in view')
  eq(sees(m, {1,1}, {5,1}, nil, {b={2,2}}), false, 'all of it is behind the wall')
  ok, s = sees(open(6,6), {1,1}, {3,1}, nil, {a={2,2}})
  eq(T.adjacent(s, 'a', 'b'), true, 'a 2x2 figure is next to anything touching any of its squares')
  eq(sees(open(6,1), {1,1}, {5,1}, {{4,1}}, {a={2,1}}), false, 'a 2x1 figure in a corridor is still blocked by a figure')
end
do -- Massive: figures do not block line of sight to or from a Massive figure
  eq(sees(open(6,1), {1,1}, {6,1}, {{3,1}}, {b={1,1}}, {b={massive=true}}), true, 'to a Massive figure, past another figure')
  eq(sees(open(6,1), {1,1}, {6,1}, {{3,1}}, nil, {a={massive=true}}), true, 'from one')
  eq(sees({rows={'..b...'}}, {1,1}, {6,1}, nil, nil, {a={massive=true}}), false, 'blocking terrain still blocks')
end
do -- Mobile and Massive figures standing in blocking terrain can be seen and counted to (Mobile; FAQ on Massive)
  local fresh = game({rows={'..b..'}}, {fig('a','rebel',1,1), fig('b','imperial',3,1,nil,{mobile=true})})
  eq(T.sight(fresh, 'a', 'b'), true, 'in sight'); eq(T.distance(fresh, 'a', 'b'), 2, 'counted to')
end

-- Counting spaces ----------------------------------------------------------------------------------------------
do
  local _, s = sees(open(7,7), {1,1}, {4,7}); eq(T.distance(s, 'a', 'b'), 6, 'diagonals count as one')
  _, s = sees({rows=open(5,3).rows, walls={'2,1 E', '2,2 E'}}, {2,1}, {3,1}); eq(T.distance(s, 'a', 'b'), 4, 'round the end of a wall, diagonally past it')
  _, s = sees(open(5,1), {1,1}, {5,1}, {{3,1}}); eq(T.distance(s, 'a', 'b'), 4, 'figures do not stop the count')
  _, s = sees({rows={'..b..'}}, {1,1}, {5,1}); eq(T.distance(s, 'a', 'b'), nil, 'blocking terrain stops the count')
  _, s = sees({rows={'..b..', '.....'}}, {1,1}, {5,1}); eq(T.distance(s, 'a', 'b'), 4, 'so it goes round, diagonally past its corners')
  _, s = sees({rows={'..x..'}}, {1,1}, {5,1}); eq(T.distance(s, 'a', 'b'), 4, 'impassable terrain does not')
  _, s = sees({rows=open(5,1).rows, impassable={'2,1 E'}}, {1,1}, {5,1}); eq(T.distance(s, 'a', 'b'), 4, 'nor an impassable edge')
  _, s = sees(open(6,2), {1,1}, {4,1}, nil, {b={2,2}}); eq(T.distance(s, 'a', 'b'), 3, 'to the nearest square of a large figure')
  eq(T.distance(s, 'a', 'b', '5,2'), 4, 'or to the square targeted')
  _, s = sees({rows=open(5,1).rows, doors={{id='d', at='2,1 E'}}}, {1,1}, {5,1})
  eq(T.distance(s, 'a', 'b'), nil, 'a closed door')
  s.doors.d.open = true; eq(T.distance(s, 'a', 'b'), 4, 'an open door')
end

print('Imperial Assault line of sight tests passed')

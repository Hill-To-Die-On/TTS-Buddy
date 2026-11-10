-- The Flamme Rouge Workshop table profile: track geometry, card values and seat spots.
-- Tile transforms are our own measurements of the cached save (in the profile), not the save itself.
dofile('tts/workshop/json.lua')
dofile('tts/workshop/geometry.lua')
dofile('tts/flamme-rouge/rules.lua')
dofile('tts/flamme-rouge/profile.lua')
dofile('tts/flamme-rouge/workshop-table.lua')
local FR, P, FRT, G = FlammeRouge, FlammeRougeProfile, FlammeRougeTable, Workshop.geometry
local function eq(a,b,label) assert(a==b,(label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end

-- The course in the profile is the rules engine's course, square for square.
local course = FR.avenueCorsoPaseo()
eq(#P.tiles, #course.tiles)
for i,tile in ipairs(P.tiles) do
  eq(tile.letter, course.tiles[i].letter, 'tile '..i)
  eq(#FRT.shape(P, tile.shape).squares, course.tiles[i].squares, 'squares on tile '..tile.letter)
end
local squares = FRT.squares(P, FRT.profileTransforms(P))
eq(#squares, course.track.length)
for sq=1,6 do eq(squares[sq].tile, 'a', 'start tile square '..sq) end
eq(squares[course.track.finishLine].tile, 'u', 'the last square before the finish line is on the finish tile')
eq(squares[course.track.finishLine-1].tile, 't')
print('Workshop course layout tests passed')

-- Neighbouring square centres are evenly spaced. Squares on long tiles are 2.07 to 2.16 apart and turn squares
-- 2.37 (centres run along the middle of the road, where turn squares are longer). Stated tolerance: every gap
-- is between 1.85 and 2.6, and a gap across a tile join is within 0.2 of the gaps either side of it.
local gaps = {}
for i=2,#squares do gaps[i-1] = G.distance(squares[i-1], squares[i]) end
for i,gap in ipairs(gaps) do assert(gap>1.85 and gap<2.6, 'gap after square '..i..' is '..gap) end
for i=2,#gaps-1 do
  if squares[i].tile~=squares[i+1].tile then
    local around = (gaps[i-1]+gaps[i+1])/2
    assert(math.abs(gaps[i]-around)<0.2, 'join after square '..i..': '..gaps[i]..' against '..around)
  end
end
-- The two lanes of a square are distinct, about a lane apart, and lane 1 is on the right in the direction of travel.
for i,s in ipairs(squares) do
  local l1, l2 = s.lanes[1], s.lanes[2]
  local apart = G.distance(l1, l2)
  assert(apart>0.9 and apart<1.2, 'lanes of square '..i..' are '..apart..' apart')
  local rx, rz = G.rightOf(s.hx, s.hz)
  assert((l1.x-s.x)*rx+(l1.z-s.z)*rz>0, 'lane 1 of square '..i..' is on the right')
end
for i=1,#squares do for j=i+1,#squares do for a=1,2 do for b=1,2 do
  assert(G.distance(squares[i].lanes[a], squares[j].lanes[b])>0.9, 'lane points of squares '..i..' and '..j..' overlap')
end end end end
-- The race runs from the start tile in the north-east corner (heading west) to the finish tile, south of centre.
assert(squares[1].x>squares[5].x and math.abs(squares[1].hx+1)<0.01, 'the start tile heads west')
assert(squares[1].lanes[1].z>squares[1].z, 'heading west, the right-hand lane is the north side')
print('Workshop track geometry tests passed')

-- Card values read off the card sheets, and which deck a card belongs to.
local function values(first) local out={} for id=first,first+4 do out[#out+1]=FRT.cardValue(P, id) end table.sort(out) return table.concat(out, ',') end
for _,first in ipairs({100,105,110,115}) do eq(values(first), '3,4,5,6,7', 'Rouleur block '..first) end
for _,first in ipairs({700,705,710,715}) do eq(values(first), '2,3,4,5,9', 'Sprinteur block '..first) end
eq(FRT.cardValue(P, 100), 7, 'the black Rouleur sheet starts with its 7'); eq(FRT.cardValue(P, 101), 3)
eq(FRT.cardValue(P, 500), 2); eq(FRT.cardValue(P, 601), 2); eq(FRT.cardValue(P, 300), nil, 'stage cards have no value')
local team, kind = FRT.cardOwner(P, 117); eq(team, 'red'); eq(kind, 'R')
team, kind = FRT.cardOwner(P, 709); eq(team, 'blue'); eq(kind, 'S')
team, kind = FRT.cardOwner(P, 601); eq(team, 'exhaustion'); eq(kind, 'S')
eq(FRT.cardOwner(P, 403), nil)
assert(FRT.belongs(P, 117, 'red', 'R') and FRT.belongs(P, 500, 'red', 'R'), 'own cards and exhaustion cards count')
assert(not FRT.belongs(P, 117, 'red', 'S') and not FRT.belongs(P, 112, 'red', 'R') and not FRT.belongs(P, 601, 'red', 'R'))
-- Every rider deck in the save matches its block (deck IDs as listed in the profile check).
for teamName,t in pairs(P.teams) do for _,k in ipairs({'R','S'}) do
  local first = FRT.block(P, teamName, k).first
  for id=first,first+4 do local ot, ok = FRT.cardOwner(P, id); eq(ot, teamName); eq(ok, k) end
end end
print('Workshop card value tests passed')

-- Seats and spots.
eq(P.opposite.Red, 'Green'); eq(P.opposite.Blue, 'Brown'); eq(P.seatTeam.Brown, 'black')
local spots = FRT.spots(P, 'blue', 'R')
eq(spots.deck.x, -19.45); assert(math.abs(spots.commit.z-(18.61-3.3))<1e-9, 'commit spot is towards the track')
assert(spots.recycle.z>18.58+2.6, 'recycle spot is off the board, away from the track')
local south = FRT.spots(P, 'green', 'S')
assert(south.commit.z>south.deck.z and south.recycle.z<south.deck.z, 'south seats face the other way')
-- Nearest free start lane: a point near square 3 lane 2 snaps there, and a taken lane falls back to the next nearest.
local target = squares[3].lanes[2]
local sq, lane = FRT.nearestStart(squares, 5, {x=target.x+0.2, z=target.z-0.1}, {}, 1.25)
eq(sq, 3); eq(lane, 2)
sq, lane = FRT.nearestStart(squares, 5, {x=target.x+0.2, z=target.z-0.1}, {['3:2']=true}, 1.25)
eq(sq, 3); eq(lane, 1)
eq(FRT.nearestStart(squares, 5, {x=squares[6].x, z=squares[6].z}, {}, 1.25), nil, 'square 6 is past the start line')
eq(FRT.nearestStart(squares, 5, {x=0, z=30}, {}, 1.25), nil)
print('Workshop seat and spot tests passed')

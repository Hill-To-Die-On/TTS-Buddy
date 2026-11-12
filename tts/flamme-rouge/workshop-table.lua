-- Reading the Flamme Rouge Workshop table through its profile: squares and lanes from tile positions, card values,
-- seat spots and a check that the live table matches the profile. Pure functions; table access goes through T.
FlammeRougeTable = {}
local FRT = FlammeRougeTable
local G = Workshop.geometry

local mirrored = {}
function FRT.shape(P, name)
  local s = P.shapes[name]
  if not s.mirrorOf then return s end
  local key = P.id..':'..name
  if not mirrored[key] then
    local base = P.shapes[s.mirrorOf]
    local squares = {}
    for i,q in ipairs(base.squares) do squares[i] = {base.w-1-q[1], q[2], -q[3], q[4]} end
    mirrored[key] = {w=base.w, h=base.h, squares=squares}
  end
  return mirrored[key]
end

function FRT.profileTransforms(P)
  local out = {}
  for i,t in ipairs(P.tiles) do out[i] = {pos={x=t.x, y=P.tableY, z=t.z}, rot={x=0, y=t.rotY, z=t.rotZ}, scale=t.scale} end
  return out
end

-- Every square of the course in order: centre, direction of travel and both lane points.
function FRT.squares(P, transforms)
  local out = {}
  for i,tile in ipairs(P.tiles) do
    local t, shape = transforms[i], FRT.shape(P, tile.shape)
    local offset = P.laneOffsetPx*G.unitsPerPixel(shape, t.scale)
    for _,q in ipairs(shape.squares) do
      local x, z = G.toWorld(t, shape, q[1], q[2])
      local hx, hz = G.headingToWorld(t, q[3], q[4])
      local rx, rz = G.rightOf(hx, hz)
      local y = t.pos.y
      out[#out+1] = {x=x, y=y, z=z, hx=hx, hz=hz, tile=tile.letter,
        lanes={{x=x+offset*rx, y=y, z=z+offset*rz}, {x=x-offset*rx, y=y, z=z-offset*rz}}}
    end
  end
  return out
end

local lookup = {}
local function cards(P)
  if not lookup[P.id] then
    local values, owners, blocks = {}, {}, {}
    for _,b in ipairs(P.cardBlocks) do
      blocks[b.team..'-'..b.kind] = b
      for i,v in ipairs(b.values) do values[b.first+i-1] = v; owners[b.first+i-1] = b end
    end
    lookup[P.id] = {values=values, owners=owners, blocks=blocks}
  end
  return lookup[P.id]
end
function FRT.cardValue(P, id) return cards(P).values[tonumber(id) or -1] end
-- Which deck a card comes from, without its value. Used to recognise a face-down card on a commit spot.
function FRT.cardOwner(P, id)
  local b = cards(P).owners[tonumber(id) or -1]
  if b then return b.team, b.kind end
end
function FRT.belongs(P, id, team, kind)
  local t, k = FRT.cardOwner(P, id)
  return k==kind and (t==team or t=='exhaustion')
end
function FRT.block(P, team, kind) return cards(P).blocks[team..'-'..kind] end

function FRT.spots(P, team, kind)
  local t = P.teams[team]
  local d = t[kind].deckPos
  return {deck={x=d.x, z=d.z}, commit={x=d.x, z=d.z+t.toward*P.commitOffset},
    recycle={x=d.x, z=d.z-t.toward*P.recycleOffset}, discard={x=t.discard.x, z=t.discard.z}}
end

-- The nearest free lane behind the start line within reach of a point, as square and lane.
function FRT.nearestStart(squares, startArea, point, taken, reach)
  local best, bestSq, bestLane = nil, nil, nil
  for sq=1,startArea do for lane=1,2 do
    if not taken[sq..':'..lane] then
      local d = G.distance(squares[sq].lanes[lane], point)
      if d<=reach and (not best or d<best) then best, bestSq, bestLane = d, sq, lane end
    end
  end end
  return bestSq, bestLane, best
end

-- Compare the live table with the profile. Returns a list of plain sentences and how many profile objects were found.
local function angleOff(a, b) local d = math.abs((a-b)%360); return math.min(d, 360-d) end
function FRT.check(P, T)
  local problems, found, total = {}, 0, 0
  local function need(guid, label)
    total = total+1
    local obj = T.get(guid)
    if obj then found = found+1 else problems[#problems+1] = label..' ('..guid..') is missing.' end
    return obj
  end
  for _,tile in ipairs(P.tiles) do
    local obj = need(tile.guid, 'Track tile '..string.upper(tile.letter))
    if obj then
      local t = T.transform(obj)
      local moved = G.distance(t.pos, {x=tile.x, z=tile.z})
      if moved>0.5 then problems[#problems+1] = string.format('Track tile %s is %.1f units from where the profile expects it.', string.upper(tile.letter), moved) end
      if angleOff(t.rot.y, tile.rotY)>3 then problems[#problems+1] = 'Track tile '..string.upper(tile.letter)..' is turned differently from the profile.' end
    end
  end
  -- A deck that was emptied and reshuffled during a race has a new GUID (TTS can't set one), so any pile on the
  -- deck's spot counts. Nothing is read from the pile.
  local function pileAt(spot)
    for _,obj in ipairs(T.objects()) do
      if (T.isCard(obj) or T.isDeck(obj)) and G.distance(T.position(obj), spot)<=1.4 then return obj end
    end
  end
  for _,teamName in ipairs({'blue','red','black','green'}) do
    local team = P.teams[teamName]
    need(team.board, team.label..' player board')
    for _,kind in ipairs({'R','S'}) do
      local rider = kind=='R' and 'Rouleur' or 'Sprinteur'
      need(team[kind].figurine, team.label..' '..rider..' figurine')
      if T.get(team[kind].deck) or pileAt(FRT.spots(P, teamName, kind).deck) then found, total = found+1, total+1
      else need(team[kind].deck, team.label..' '..rider..' deck') end
    end
  end
  need(P.exhaustion.R.deck, 'Rouleur exhaustion deck')
  need(P.exhaustion.S.deck, 'Sprinteur exhaustion deck')
  for _,seat in ipairs(P.seats) do
    if not T.hasHand(seat) then problems[#problems+1] = 'There is no '..seat..' hand zone.' end
  end
  return problems, found, total
end

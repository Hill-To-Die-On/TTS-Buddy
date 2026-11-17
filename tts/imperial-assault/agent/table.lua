-- The Imperial Assault table: Buddy's own grid on the Imperial Assault 3D table, and its own pieces on it, kept in step
-- with the play (tts/imperial-assault/agent/play.lua). The play is the authority; the table follows it.
--
-- Why Buddy's own grid: the mod's 3D Aftermath model does not match the Campaign Guide's layout under any turn, mirror
-- or shift (maps/aftermath.lua, alignment), so its squares can't be trusted for line of sight. Buddy draws the guide's
-- grid with vector lines (walls, blocking edges, the door, deployment points, difficult squares), labels its columns
-- and rows, and puts plain markers of its own on it: a pawn for each figure, blocks for the terminals, crates and the
-- door. Nothing of the mod's is moved; its own vector lines are kept and put back on cleanup. A layout says where the
-- grid sits; LAYOUTS can later carry one lined up with a mod map, if a live load shows one matches.
--
-- The mod's trackers: threat, threat level and round are kept in step through its own global functions when they are
-- there (ThreatAdd, ThreatSub, ThreatLevelAdd, EndofRound, read back with getThreat, getRound, getThreatLevel), called
-- as the games master colour, Black. Each call is guarded; a table without them just shows Buddy's own numbers.
IATable = IATable or {}
local IT = IATable

IT.LAYOUTS = {
  -- Measured on the live table on 12 November 2026: the mod's Menu tile covers the centre (x -15.9 to 11.5, z -6 to 11),
  -- condition and dice token rows stand at z 35.7, and the table's surface is at y 0.23. The clear strip between the
  -- Menu and the northern row holds the grid (x -14 to 10, z 15 to 31) and its numbers.
  aftermath = {origin={x=-2, z=23}, square=2.0, y=0.3, how='Buddy\'s own grid, in the clear strip north of the mod\'s Menu tile (measured live)', sure='high'},
}
IT.NEAR = 0.35 -- in squares: a piece this close to its spot is left alone
IT.READ = 0.45 -- in squares: a pawn this close to a square's centre is in that square
IT.COLOURS = {rebel={0.25, 0.55, 1}, imperial={0.85, 0.85, 0.85}, wall={0.85, 0.2, 0.15}, blocked={1, 0.55, 0.1},
  impassable={0.9, 0.9, 0.2}, door={0.6, 0.35, 0.15}, floor={0.35, 0.35, 0.35}, difficult={0.3, 0.75, 0.3},
  green={0.2, 0.8, 0.2}, yellow={0.95, 0.85, 0.1}, red={0.9, 0.15, 0.15}, entrance={0.25, 0.55, 1},
  terminal={0.2, 0.7, 0.95}, crate={0.55, 0.35, 0.15}}

-- A layout may also carry rotation (0, 90, 180 or 270 degrees, turning the grid about its centre as seen from above),
-- lines=false (draw none of Buddy's grid lines: the mod's own map shows the squares) and markers=false (no blocks of
-- Buddy's for terminals and crates: the mod's own are there). Those three are for a mod map that lines up with
-- Buddy's grid; the agent's layout control sets them from a live measurement (p.layout).
local function layoutFor(p) return p.layout or IT.LAYOUTS[p.mission.map.grid] or IT.LAYOUTS.aftermath end
IT.layoutFor = layoutFor
local function gridOf(p) return IAMap.maps[p.mission.map.grid] end
local function size(grid) return #grid.rows[1], #grid.rows end
local function turn(L)
  local a = math.rad(L.rotation or 0)
  return math.cos(a), math.sin(a)
end
function IT.validLayout(L)
  if type(L)~='table' or type(L.origin)~='table' or type(L.origin.x)~='number' or type(L.origin.z)~='number' then return 'a layout needs origin {x, z}' end
  if type(L.square)~='number' or L.square<=0.2 or L.square>20 then return 'a layout needs a square size from 0.2 to 20' end
  if L.rotation~=nil and (type(L.rotation)~='number' or L.rotation%90~=0) then return 'a layout turns by quarter turns only (0, 90, 180 or 270)' end
  return nil
end

-- Squares and the table -------------------------------------------------------------------------------------------
-- Square (x, y) of a w by h grid, unturned: x runs east (+x on the table), y south (-z), so north is towards the
-- Rebels. A rotation turns that about the origin.
function IT.corner(L, grid, cx, cy)
  local W, H = size(grid)
  local dx, dz = (cx-W/2)*L.square, (H/2-cy)*L.square
  local c, s = turn(L)
  return {x=L.origin.x+dx*c+dz*s, y=L.y, z=L.origin.z-dx*s+dz*c}
end
function IT.centre(L, grid, x, y, w, h)
  w, h = w or 1, h or 1
  local a = IT.corner(L, grid, x-1, y-1)
  local b = IT.corner(L, grid, x-1+w, y-1+h)
  return {x=(a.x+b.x)/2, y=L.y, z=(a.z+b.z)/2}
end
-- The square a table position is in, if it is clearly in one.
function IT.squareAt(L, grid, pos)
  local W, H = size(grid)
  local c, s = turn(L)
  local px, pz = pos.x-L.origin.x, pos.z-L.origin.z
  local dx, dz = px*c-pz*s, px*s+pz*c
  local fx = dx/L.square+W/2
  local fy = H/2-dz/L.square
  local x, y = math.floor(fx)+1, math.floor(fy)+1
  if x<1 or y<1 or x>W or y>H then return nil end
  local dx, dy = fx-(x-0.5), fy-(y-0.5)
  if math.abs(dx)>IT.READ or math.abs(dy)>IT.READ then return nil end
  return x, y
end

-- The grid, drawn ------------------------------------------------------------------------------------------------
local function line(a, b, colour, thickness) return {points={{a.x, a.y+0.02, a.z}, {b.x, b.y+0.02, b.z}}, color=colour, thickness=thickness or 0.05} end
local function edgeLine(L, grid, at, colour, thickness)
  local x, y, side = string.match(at, '^(%d+),(%d+)%s+([NESW])$')
  x, y = tonumber(x), tonumber(y)
  local a, b = nil, nil
  if side=='N' then a, b = {x-1, y-1}, {x, y-1}
  elseif side=='S' then a, b = {x-1, y}, {x, y}
  elseif side=='W' then a, b = {x-1, y-1}, {x-1, y}
  else a, b = {x, y-1}, {x, y} end
  return line(IT.corner(L, grid, a[1], a[2]), IT.corner(L, grid, b[1], b[2]), colour, thickness)
end
local function squareOutline(L, grid, x, y, colour, inset, thickness)
  local i = inset or 0
  local c = {IT.corner(L, grid, x-1+i, y-1+i), IT.corner(L, grid, x-i, y-1+i), IT.corner(L, grid, x-i, y-i), IT.corner(L, grid, x-1+i, y-i)}
  local out = {}
  for k=1,4 do out[#out+1] = line(c[k], c[k%4+1], colour, thickness) end
  return out
end

-- Every line of the grid: square edges, then walls, blocking and impassable edges, the door, points and terrain.
function IT.gridLines(p, doorsOpen)
  local L, grid = layoutFor(p), gridOf(p)
  local C = IT.COLOURS
  local out = {}
  local function add(list) for _,l in ipairs(list) do out[#out+1] = l end end
  local W, H = size(grid)
  local function open(x, y) local row = grid.rows[y]; local c = row and row:sub(x, x); return c~=nil and c~='' and c~='#' end
  for y=1,H do for x=1,W do
    if open(x, y) then
      -- Each square's north and west edge, and the south and east ones on its far side when nothing is there.
      out[#out+1] = edgeLine(L, grid, x..','..y..' N', open(x, y-1) and C.floor or C.wall, open(x, y-1) and 0.03 or 0.12)
      out[#out+1] = edgeLine(L, grid, x..','..y..' W', open(x-1, y) and C.floor or C.wall, open(x-1, y) and 0.03 or 0.12)
      if not open(x, y+1) then out[#out+1] = edgeLine(L, grid, x..','..y..' S', C.wall, 0.12) end
      if not open(x+1, y) then out[#out+1] = edgeLine(L, grid, x..','..y..' E', C.wall, 0.12) end
      if grid.rows[y]:sub(x, x)=='d' then add(squareOutline(L, grid, x, y, C.difficult, 0.2, 0.05)) end
    end
  end end
  for _,at in ipairs(grid.walls or {}) do out[#out+1] = edgeLine(L, grid, at, C.wall, 0.12) end
  for _,at in ipairs(grid.blocked or {}) do out[#out+1] = edgeLine(L, grid, at, C.blocked, 0.12) end
  for _,at in ipairs(grid.impassable or {}) do out[#out+1] = edgeLine(L, grid, at, C.impassable, 0.12) end
  for _,d in ipairs(grid.doors or {}) do
    if not (doorsOpen and doorsOpen[d.id]) then
      for _,at in ipairs(type(d.at)=='table' and d.at or {d.at}) do out[#out+1] = edgeLine(L, grid, at, C.door, 0.2) end
    end
  end
  for _,pt in ipairs(p.mission.map.points or {}) do
    local x, y = string.match(pt.at, '^(%d+),(%d+)$')
    local colour = C[pt.colour or pt.kind] or C.floor
    local live = pt.kind~='deployment' or p.activePoints[pt.id]==true
    if live then add(squareOutline(L, grid, tonumber(x), tonumber(y), colour, 0.08, 0.08)) end
  end
  return out
end

-- The pieces ------------------------------------------------------------------------------------------------------
local function spawn(spec)
  if not spawnObject then return nil end
  local ok, obj = pcall(spawnObject, spec)
  if ok then return obj end
end
local function setup(obj, name, description, tint)
  if not obj then return end
  pcall(function() obj.setName(name) end)
  if description then pcall(function() obj.setDescription(description) end) end
  if tint then pcall(function() obj.setColorTint(tint) end) end
end
local function dist(a, b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end

-- What Buddy put on the table: st.pieces[key] = guid. Keys: 'figure:<id>', 'object:<id>', 'label:<n>'.
local function piece(st, T, k) local g = st.pieces[k]; return g and T.get(g) end

local function figureText(p, f)
  local parts = {}
  local health = IATactics.stat(f, 'health')
  parts[#parts+1] = f.damage..' of '..health..' damage'
  if f.unit.hero then parts[#parts+1] = f.strain..' strain'; if f.wounded then parts[#parts+1] = 'wounded' end end
  local conds = {}
  for c in pairs(f.conditions) do conds[#conds+1] = c end
  table.sort(conds)
  if #conds>0 then parts[#parts+1] = table.concat(conds, ', ') end
  return table.concat(parts, '; ')
end

-- Moves, adds and removes Buddy's pieces to match the play. Returns how many changed.
function IT.sync(st, T, p)
  local L, grid = layoutFor(p), gridOf(p)
  local s = p.s
  local changed = 0
  -- On the mod's map, the mod's own figures (agent/modfigures.lua): Buddy's numbers pushed to them first.
  local MF = IAModFigures
  if MF then MF.push(st, T, p) end
  -- The mod's terminals, crates and doors on its map, likewise (agent/modmap.lua).
  if IAModMap then changed = changed+IAModMap.pushPieces(st, T, p) end
  local function mods(k) return MF~=nil and MF.owned(st, k) end
  local function place(k, pos, make, name, description, tint)
    local obj = piece(st, T, k)
    if not obj then
      obj = make(pos)
      if obj then st.pieces[k] = obj.getGUID(); changed = changed+1 end
    elseif T.settled(obj) and dist(T.position(obj), pos)>IT.NEAR*L.square then
      -- A piece someone is holding is left alone until they put it down.
      T.move(obj, pos); changed = changed+1
    end
    if obj and not mods(k) then
      local said = st.labels[k]
      local now = name..'|'..(description or '')
      if said~=now then setup(obj, name, description, tint); st.labels[k] = now end
    end
    return obj
  end
  local function drop(k)
    -- A figure of the mod's is never destroyed by Buddy: IAModFigures.push gave it 0 health, and the mod took it off.
    if mods(k) then st.pieces[k], st.labels[k], st.modOwned[k] = nil, nil, nil; return end
    local obj = piece(st, T, k)
    if obj then pcall(function() obj.destruct() end); changed = changed+1 end
    st.pieces[k] = nil; st.labels[k] = nil
  end
  for _,id in ipairs(s.order) do
    local f = s.figures[id]
    local k = 'figure:'..id
    if IAPlay.isObject(f) then
      -- An attackable object (a terminal, a resealed door) has a marker below, not a pawn.
    elseif f.alive and MF and MF.pending(st, id) then
      -- Its group's figures are on their way from the mod's deployment card: no pawn meanwhile.
    elseif f.alive then
      local pos = IT.centre(L, grid, f.x, f.y, f.w, f.h)
      pos.y = L.y+0.5
      local big = f.w>1 or f.h>1
      place(k, pos, function(at)
        return spawn({type=big and 'BlockSquare' or 'PlayerPawn', position=at, rotation={x=0, y=180, z=0},
          scale=big and (((L.rotation or 0)%180==90) and {x=f.h*L.square*0.4, y=0.4, z=f.w*L.square*0.4} or {x=f.w*L.square*0.4, y=0.4, z=f.h*L.square*0.4})
            or {x=L.square*0.45, y=L.square*0.45, z=L.square*0.45}})
      end, IAPlay.figureName(p, id), figureText(p, f), IT.COLOURS[f.side])
    else drop(k) end
  end
  -- Terminals and crates from the mission's own list (IAPlay.objectsView); a resealed door is a marker on its square.
  for _,ob in ipairs(IAPlay.objectsView(p)) do
    local k = 'object:'..ob.id
    if ob.kind=='door' or not ob.at then
      -- A door, attackable or not, is drawn as a line (it covers the squares on both sides); it has no block of its own.
    elseif ob.destroyed or L.markers==false then drop(k)
    else
      local x, y = string.match(ob.at, '^(%d+),(%d+)$')
      local pos = IT.centre(L, grid, tonumber(x), tonumber(y))
      pos.y = L.y+0.3
      local left = ob.health and (ob.health-(ob.damage or 0))..' of '..ob.health..' health' or nil
      place(k, pos, function(at)
        return spawn({type='BlockSquare', position=at, scale={x=L.square*0.25, y=0.25, z=L.square*0.25}})
      end, IAPlay.objectName(p, ob.id), left, IT.COLOURS[ob.kind] or IT.COLOURS.door)
    end
  end
  -- The grid's lines, redrawn when a door or point changes.
  local doors = {}
  for id,d in pairs(s.doors) do if d.open then doors[id] = true end end
  local active = {}
  for id,on in pairs(p.activePoints) do if on then active[#active+1] = id end end
  table.sort(active)
  local doorKeys = {} for id in pairs(doors) do doorKeys[#doorKeys+1] = id end
  table.sort(doorKeys)
  local sig = table.concat(doorKeys, ',')..'|'..table.concat(active, ',')
  if st.linesSig~=sig then
    if st.modLines==nil then st.modLines = T.existingLines() end
    local all = {}
    for _,l in ipairs(st.modLines) do all[#all+1] = l end
    if L.lines~=false then for _,l in ipairs(IT.gridLines(p, doors)) do all[#all+1] = l end end
    T.lines(all)
    st.linesSig = sig
    changed = changed+1
  end
  -- Column and row numbers along the north and west edges.
  if not st.labelled and L.lines~=false then
    st.labelled = true
    local W, H = size(grid)
    local n = 0
    local function text(pos, value)
      n = n+1
      local obj = spawn({type='3DText', position=pos, rotation={x=90, y=180, z=0}})
      if obj then
        pcall(function() obj.TextTool.setValue(value) end)
        pcall(function() obj.TextTool.setFontSize(48) end)
        st.pieces['label:'..n] = obj.getGUID()
      end
    end
    for x=1,W do local c = IT.centre(L, grid, x, 1); text({x=c.x, y=L.y, z=c.z+L.square*0.85}, tostring(x)) end
    for y=1,H do local c = IT.centre(L, grid, 1, y); text({x=c.x-L.square*0.85, y=L.y, z=c.z}, tostring(y)) end
  end
  return changed
end

-- Takes every piece of Buddy's off the table and puts the mod's own lines back.
function IT.clear(st, T)
  for k,g in pairs(st.pieces) do
    local obj = not (IAModFigures and IAModFigures.owned(st, k)) and T.get(g)
    if obj then pcall(function() obj.destruct() end) end
  end
  if IAModFigures then IAModFigures.clear(st) end
  st.pieces, st.labels, st.labelled, st.linesSig = {}, {}, false, nil
  if st.modLines then T.lines(st.modLines); st.modLines = nil end
end

-- Reading a person's move: the square a figure's pawn now stands in, if it is at rest and clearly in one.
function IT.readFigure(st, T, p, id)
  local obj = piece(st, T, 'figure:'..id)
  if not obj or not T.settled(obj) then return nil end
  return IT.squareAt(layoutFor(p), gridOf(p), T.position(obj))
end

-- The mod's trackers --------------------------------------------------------------------------------------------------
-- The games master's colour as the mod's controls see a clicking player.
IT.BLACK = {color='Black', steam_name='Buddy', host=false, admin=true}
local function call(name, ...)
  local f = _G and _G[name]
  if type(f)~='function' then return false end
  local ok, out = pcall(f, ...)
  if ok then return true, out end
  return false
end
IT.callMod = call
local function read(name)
  local ok, v = call(name)
  if ok and type(v)=='number' then return v end
  return nil
end

-- Brings the mod's threat, threat level and round to the play's, through the mod's quiet setters (setRound,
-- setThreatLevel, setThreat: one number each, no chat line, no colour check, no cap; audit finding 3), never the
-- panel's clickers, which print a line a step and wrap (round 20 back to 1 with no threat, threat level 6 back to 2).
-- When the round moves on, flipATs readies the mod's activation icons. In a campaign, setCredits shows the party's
-- credits. Buddy keeps threat within 0 to 20 itself. Returns what it did, for the tests and the notes.
function IT.syncTrackers(st, T, p)
  if st.trackers==false then return {} end
  local s = p.s
  local did = {}
  local function set(setter, getter, want)
    if want==nil then return end
    if read(getter)~=want and call(setter, want) then did[#did+1] = setter end
  end
  local round = read('getRound')
  if round and round~=s.round then
    if round<s.round and call('flipATs') then
      did[#did+1] = 'flipATs'
      if IAModFigures then IAModFigures.readied(st) end
    end
    if call('setRound', s.round) then did[#did+1] = 'setRound' end
  end
  set('setThreatLevel', 'getThreatLevel', s.threatLevel)
  set('setThreat', 'getThreat', math.max(0, math.min(20, s.threat or 0)))
  for _,d in ipairs(IT.syncCampaign(st)) do did[#did+1] = d end
  return did
end

-- The mod's Rebel Credits and Rebel XP trackers from the campaign record, through its quiet setters (setCredits,
-- setXP; the mod keeps one XP number for the party, so it shows the heroes' unspent XP together). Called whenever the
-- record moves on: after a mission's result, each choice between missions, and with the other trackers.
function IT.syncCampaign(st)
  local did = {}
  local cs = st.campaign
  local r = cs and cs.record
  if not r or st.trackers==false then return did end
  if r.credits and st.creditsShown~=r.credits and call('setCredits', r.credits) then
    st.creditsShown = r.credits
    did[#did+1] = 'setCredits'
  end
  local xp = 0
  for _,h in ipairs(r.heroes or {}) do xp = xp+(h.xp or 0) end
  if st.xpShown~=xp and call('setXP', xp) then
    st.xpShown = xp
    did[#did+1] = 'setXP'
  end
  return did
end

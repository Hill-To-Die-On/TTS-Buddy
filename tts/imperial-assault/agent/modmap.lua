-- Imperial Assault: missions on the mod's own 3D map (Imperial Assault 3D's LoadMap), with Buddy's grid as the fallback.
-- docs/notes/imperial-assault-mod-features.md, D1 to D3: the mod's Core map models fit the Campaign Guide's grids. Its
-- LoadMap takes the map model out of its bag, sets it on the table and swaps the table cloth; about 500 frames later the
-- model lets go of its doors, terminals and crates (described "Current Map"). LoadMap has no guard against a second load.
--
-- IAModMap.layout(grid)            -> the D3 layout for that grid (Buddy's layout format, lines and markers off), or nil
-- IAModMap.start(st, T, p)         -> true when it has called LoadMap (or found the map already out): the agent then holds
--                                     the play and Buddy's pieces until IAModMap.tick settles it
-- IAModMap.tick(st, T)             -> after M.SETTLE seconds, checks the mod's terminals and crates against the grid and
--                                     sets p.layout to the mod's map, or leaves Buddy's own grid; returns true when settled
IAModMap = IAModMap or {}
local M = IAModMap

M.SETTLE = 10 -- seconds: the model lets go of its markers 500 frames (about eight seconds) after it lands
M.Y = 2.2     -- height to set pieces at on the mod's map (its model stands at y 1.37)
-- D3's layouts, our own derivation from the model's children: the grid's centre (x, z) and the square's size in table
-- units, no turn. Breaking Point, Impounded and Means of Production fit with two markers only (a half turn fits as
-- well), so they are left out until checked live.
M.LAYOUTS = {
  aftermath={x=-1.50, z=-0.50, square=6.000}, ['a-new-threat']={x=2.09, z=-0.09, square=3.400},
  ['a-simple-task']={x=-4.17, z=-2.01, square=4.250}, brushfire={x=-2.62, z=-0.12, square=3.750},
  captured={x=-3.07, z=-0.14, square=4.300}, ['chain-of-command']={x=-4.72, z=1.06, square=4.440},
  ['desperate-hour']={x=-3.10, z=0.04, square=3.300}, ['drawn-in']={x=1.75, z=1.02, square=4.500},
  ['fly-solo']={x=-1.89, z=-2.52, square=3.667}, ['friends-of-old']={x=-5.46, z=2.69, square=4.850},
  ['generous-donations']={x=-2.15, z=1.00, square=4.150}, ['high-moon']={x=2.13, z=-2.01, square=4.550},
  homecoming={x=-0.95, z=1.00, square=4.100}, ['imperial-hospitality']={x=0.15, z=-1.01, square=4.300},
  incoming={x=0.80, z=0.00, square=3.600}, indebted={x=-5.42, z=1.36, square=4.050},
  ['last-stand']={x=-3.10, z=0.04, square=3.300}, ['loose-cannon']={x=-5.42, z=0.00, square=5.030},
  ['luxury-cruise']={x=3.72, z=1.50, square=4.000}, ['sorry-about-the-mess']={x=-2.41, z=2.29, square=4.350},
  ['target-of-opportunity']={x=-4.52, z=-1.15, square=4.500}, temptation={x=-1.53, z=-1.30, square=5.150},
  ['the-source']={x=1.96, z=0.53, square=4.393}, ['the-spice-job']={x=1.33, z=-0.97, square=4.650},
  ['under-siege']={x=2.50, z=0.83, square=3.350}, ['vipers-den']={x=0.13, z=-2.91, square=4.800},
  wanted={x=-2.59, z=-0.74, square=5.236},
}

function M.layout(grid)
  local d = M.LAYOUTS[grid]
  if not d then return nil end
  return {origin={x=d.x, z=d.z}, square=d.square, rotation=0, y=M.Y, lines=false, markers=false,
    how='the mod\'s own 3D map (LoadMap), at its D3 layout', sure='offline fit'}
end

local function norm(s) return string.lower(string.gsub(tostring(s or ''), '[^%w]', '')) end

-- The decks a mission's card may be in: the story decks, Buddy's side mission deck, and the mod's side mission decks.
local function missionDeck(desc)
  return desc=='Story Cards' or desc=='Buddy: side mission deck' or string.find(desc, 'Side Missions', 1, true)~=nil
end

-- The mission's card: one already out (a story card, or a side mission card), or taken out of a story deck or a side
-- mission deck by name (the mod's LoadMap reads only the card's name). One look over the table, at a mission's start.
local function findCard(T, name, st)
  local want = norm(name)
  local decks = {}
  for _,obj in ipairs(T.objects()) do
    -- A loose card of that name (Buddy may have laid the story card out already); never the map model itself.
    local desc = obj.getDescription()
    if T.isCard(obj) and norm(obj.getName())==want and desc~='Current Map' then return obj end
    -- Buddy's own side mission deck first: the campaign's side missions are dealt into it.
    if T.isDeck(obj) and missionDeck(desc) then table.insert(decks, desc=='Buddy: side mission deck' and 1 or #decks+1, obj) end
  end
  for _,src in ipairs(decks) do
    local ok, names = pcall(function() return src.getObjects() end)
    for _,c in ipairs(ok and names or {}) do
      if norm(c.name)==want then
        local took, card = pcall(function()
          return src.takeObject({guid=c.guid, position={x=IASetup.SPOTS.story.x, y=IASetup.Y, z=IASetup.SPOTS.story.z}, rotation={x=0, y=0, z=0}, smooth=false})
        end)
        if took and card then return card end
      end
    end
  end
end

-- Is the map already out? LoadMap has no guard: a second call lays a second copy.
local function alreadyOut(T, name)
  local want = norm(name)
  for _,obj in ipairs(T.objects()) do
    if obj.getDescription()=='Current Map' and norm(obj.getName())==want then return true end
  end
  return false
end

-- Starts loading the mission's map through the mod, when the mod's setup is on the table, the grid has a D3 layout and
-- the mod's LoadMap is there. Returns true if the agent should wait for IAModMap.tick before drawing anything.
function M.start(st, T, p)
  local grid = p.mission.map.grid
  if not (st.setupSnap and st.setupSnap.phase~='none') or not M.LAYOUTS[grid] then return false end
  local name = p.mission.name
  local load = {mission=p.mission.id, name=name, at=T.now(), grid=grid}
  local cleared = st.justCleared
  st.justCleared = nil
  if not cleared and alreadyOut(T, name) then
    load.reused = true
  else
    if type(LoadMap)~='function' then IAAgent.say(st, T, 'The mod\'s LoadMap isn\'t there, so Buddy draws its own grid for '..name..'.'); return false end
    local card = findCard(T, name, st)
    if not card then IAAgent.say(st, T, 'Buddy can\'t find '..name..'\'s mission card on the table, so it draws its own grid.'); return false end
    local ok, why = pcall(LoadMap, card, 'Black')
    if not ok then IAAgent.say(st, T, 'The mod could not load '..name..'\'s map ('..tostring(why)..'), so Buddy draws its own grid.'); return false end
  end
  -- What is on the table now: the next mission clears it first (M.clearPrevious).
  st.modMapOut = name
  st.mapLoad = load
  IAAgent.say(st, T, load.reused and (name..'\'s map is already on the table: Buddy checks it against its grid.')
    or ('The mod lays out '..name..'\'s map. Buddy checks it against its grid in a few seconds.'))
  return true
end

-- Where a mission's door stands on the table: the middle of its edges ('c,r E' is the edge between square c,r and the
-- square east of it).
local STEP = {E={1, 0}, W={-1, 0}, S={0, 1}, N={0, -1}}
local function doorPoint(L, grid, o)
  local sx, sz, n = 0, 0, 0
  for _,e in ipairs(type(o.at)=='table' and o.at or {o.at}) do
    local x, y, side = string.match(tostring(e), '^(%d+),(%d+)%s*(%a?)$')
    x, y = tonumber(x), tonumber(y)
    if x then
      local d = STEP[side] or {0, 0}
      local a, b = IATable.centre(L, grid, x, y), IATable.centre(L, grid, x+d[1], y+d[2])
      sx, sz, n = sx+(a.x+b.x)/2, sz+(a.z+b.z)/2, n+1
    end
  end
  if n==0 then return nil end
  return {x=sx/n, z=sz/n}
end

-- The mod's detached markers against the grid, under a layout: every terminal and crate of the mission must stand on a
-- square of the same kind, and the doors on their edges. Returns ok, a line about it, and {[object id]=guid} for the
-- mod's own terminals, crates and doors.
function M.check(T, p, L)
  local grid = IAMap.maps[p.mission.map.grid]
  local want = {}
  for _,o in ipairs(p.mission.map.objects or {}) do
    if o.kind=='terminal' or o.kind=='crate' then want[o.at] = want[o.at] or {}; want[o.at][#want[o.at]+1] = o end
  end
  local pieces, matched, total, stray, doors = {}, 0, 0, {}, 0
  for _ in pairs(want) do total = total+1 end
  for _,obj in ipairs(T.objects()) do
    if obj.getDescription()=='Current Map' then
      local name = obj.getName()
      local kind = (string.find(name, 'Terminal', 1, true) and 'terminal') or (string.find(name, 'Crate', 1, true) and 'crate')
        or (string.find(name, 'Door', 1, true) and 'door') or nil
      if kind=='door' then
        -- Each of the mod's doors is the mission's door nearest it that has none yet.
        doors = doors+1
        local at = T.position(obj)
        local best, bestD = nil, nil
        for _,o in ipairs(p.mission.map.objects or {}) do
          local q = o.kind=='door' and not pieces[o.id] and doorPoint(L, grid, o)
          local d = q and ((q.x-at.x)^2+(q.z-at.z)^2) or nil
          if d and (not bestD or d<bestD) then best, bestD = o, d end
        end
        if best then pieces[best.id] = T.guid(obj) end
      elseif kind then
        local x, y = IATable.squareAt(L, grid, T.position(obj))
        local at = x and (x..','..y) or nil
        local here = at and want[at]
        local hit = nil
        for _,o in ipairs(here or {}) do if o.kind==kind and not pieces[o.id] and not hit then hit = o end end
        if hit then pieces[hit.id] = T.guid(obj); matched = matched+1
        else stray[#stray+1] = name..' at '..tostring(at or 'no square') end
      end
    end
  end
  local ok = total>0 and matched==total and #stray==0
  local line = matched..' of '..total..' terminals and crates on their squares'..(#stray>0 and ('; off: '..table.concat(stray, ', ')) or '')
  return ok, line, pieces
end

-- Each request while the map loads: once it has had time to let go of its markers, check it and settle the layout.
function M.tick(st, T)
  local load = st.mapLoad
  local p = st.play
  if not load or load.done or not p then return true end
  if T.now()-load.at<M.SETTLE then return false end
  load.done = true
  local L = M.layout(load.grid)
  local ok, line, pieces = M.check(T, p, L)
  st.modAside = nil
  if ok then
    p.layout = L
    st.modPieces = pieces
    IAAgent.say(st, T, load.name..' is on the mod\'s own map: '..line..'. Buddy plays on it.')
  else
    st.modPieces = nil
    IAAgent.say(st, T, 'The mod\'s map didn\'t line up with Buddy\'s grid ('..line..'), so Buddy draws its own grid.')
  end
  IAAgent.bump(st)
  return true
end

function M.waiting(st) return st.mapLoad~=nil and not st.mapLoad.done end

-- A mission in play from the table's own state (a Buddy attaching mid-mission): the map on the table must be that
-- mission's. When this state settled the mod's map for it, nothing to do. Otherwise Buddy takes its own pieces off,
-- clears whatever the mod laid out for another mission and lays out this one's (or checks the one already out), and
-- no turn is taken until it checks out (M.waiting). Returns true when it started a load.
function M.verify(st, T, p)
  local grid = p.mission.map.grid
  if not (st.setupSnap and st.setupSnap.phase~='none') or not M.LAYOUTS[grid] then return false end
  if st.mapLoad and not st.mapLoad.done then return false end
  local name = p.mission.name
  local mine, other = false, false
  for _,obj in ipairs(T.objects()) do
    if obj.getDescription()=='Current Map' then
      if norm(obj.getName())==norm(name) then mine = true else other = true end
    end
  end
  if mine and st.modPieces and st.mapLoad and st.mapLoad.mission==p.mission.id then return false end
  IAAgent.say(st, T, 'Buddy carries on '..name..' from the table\'s own state, round '..tostring(p.s.round)..'. '
    ..(mine and 'Buddy lays its map out afresh before play goes on.' or 'The table doesn\'t show its map, so Buddy clears the table and lays it out before play goes on.'))
  IATable.clear(st, T)
  -- Cleared even when it is this mission's map: an earlier Buddy may have set out its figures, which would be doubled.
  if mine or other then
    st.modMapOut = nil
    M.clearPrevious(st, T)
  end
  st.mapLoad, st.modPieces = nil, nil
  if M.start(st, T, p) then return true end
  IATable.sync(st, T, p)
  return false
end

-- Where Buddy puts the mod's pieces the mission has taken off the map (a destroyed terminal, a collected crate, an open
-- door), in a row south of the map; a door shut again goes back where it stood.
M.ASIDE = {x=-20, z=-52, step=3}

-- The mod's own terminals, crates and doors follow the mission (each request IATable.sync runs; a piece is moved only
-- when what the mission says of it changes).
function M.pushPieces(st, T, p)
  local pieces = st.modPieces
  if not pieces then return 0 end
  st.modAside = st.modAside or {}
  local off = {}
  for _,ob in ipairs(IAPlay.objectsView(p)) do off[ob.id] = (ob.destroyed or ob.open) and true or false end
  local moved = 0
  for id,guid in pairs(pieces) do
    local now, was = off[id]==true, st.modAside[id]
    if now~=(was~=nil) then
      local obj = T.get(guid)
      if obj then
        if now then
          local n = 0 for _ in pairs(st.modAside) do n = n+1 end
          st.modAside[id] = T.position(obj)
          T.move(obj, {x=M.ASIDE.x+n*M.ASIDE.step, y=st.modAside[id].y or 2, z=M.ASIDE.z})
        else
          T.move(obj, was)
          st.modAside[id] = nil
        end
        moved = moved+1
      end
    end
  end
  return moved
end

-- Before the next mission: the last mission's map off the table through the mod's own Clear Map (audit D4). It takes
-- every object described "Current Map" (the map, its markers and the Imperial figures), puts the deployment cards back
-- face down by their deck, hides the mod's bars, resets its round and threat (Buddy sets its own again after) and puts
-- each hero's figure back on its sheet, unwounded. Buddy's own pieces are gone by then (IATable.clear).
function M.clearPrevious(st, T)
  local was = st.modMapOut
  st.justCleared = nil
  if not was then
    -- A Buddy restarted mid-campaign doesn't remember the last map, but the table shows what the mod laid out for a
    -- mission: one look over the table, with the mod's setup on it, at a mission's start.
    if not (st.setupSnap and st.setupSnap.phase~='none') then return false end
    for _,obj in ipairs(T.objects()) do
      if obj.getDescription()=='Current Map' then was = 'the last mission'; break end
    end
    if not was then return false end
  end
  st.modMapOut, st.modAside = nil, nil
  local ok = IATable.callMod('clearmap')
  -- What Clear Map took is gone only next frame: M.start must not take it for a map already out.
  st.justCleared = ok
  if st.setupCache then st.setupCache.force = true end
  IAAgent.say(st, T, ok and ('Buddy cleared '..was..' from the table with the mod\'s Clear Map: its map, markers and Imperial figures are gone, the deployment cards are back by their deck and the heroes are back on their sheets.')
    or ('Buddy could not clear '..was..'\'s map with the mod\'s Clear Map: please type ClearMap in the chat.'))
  return ok
end

-- Imperial Assault: the mod's own campaign setup, as Buddy reads it and takes its part in it (Imperial Assault 3D).
-- Pure Lua over Workshop.tts(); the positions and GUIDs are our own measurements of the live table (13 and 17 November
-- 2026), not copied scripts.
--
-- The mod opens with a "Use Which Expansions?" menu (object 78932d). Its Done lays out every chosen set's cards:
-- hero sheets in rows, the Imperial class decks, the agenda sets, the story decks and the side mission decks. The
-- menu then becomes a "Friendly Help Menu" with six steps (roles; heroes to the Rebel organisers; one Imperial class;
-- six agenda sets; the campaign; the side mission deck), and its own Done shuffles the decks and removes the menu.
--
-- IASetup.read(T) -> a snapshot of the table:
--   phase        'none' (not the mod's table), 'menu' (expansions not chosen), 'choosing' (cards laid out, help menu
--                up) or 'done' (the help menu is gone)
--   expansions   {[set name]=true|false} while the menu shows its ticks
--   heroes       {{id=, name=, guid=, mat=colour|nil}}: hero sheets Buddy knows; unknown={names} for the others
--   classes      {{id=, name=, guid=, imperial=bool}}: Imperial class decks; agendas likewise ({id=, name=, guid=,
--                imperial=bool, count=}); agendaDeck: a deck of agenda cards on the Imperial mat (Buddy's, named)
--   story        {{guid=, names={...}, core=bool}}; side {red=guid, green=guid, grey=guid}; sideDeck: the built deck
--   onMat        {[colour]=hero id} and loose={names} for objects in Buddy's grid or board areas
-- IASetup.placeHero(T, snap, colour, id), placeClass(T, snap, id), placeAgenda(T, snap, ids), buildSideDeck(T, snap,
--   ids), placeStory(T, snap, mission) carry Buddy's part out through the mod's own components. Each returns true, or
--   nil and why.
IASetup = IASetup or {}
local S = IASetup

S.MENU = '78932d'
S.CLASS_BAG = 'a4c010'
-- The four Rebel organisers (the coloured playmats above the map) and the Imperial playmat: centres and half sizes.
S.MATS = {Blue={guid='336e97', x=15.4, z=58.7}, Red={guid='639cc0', x=-25.8, z=58.7}, Green={guid='84301a', x=-67.5, z=58.7},
  Purple={guid='04a641', x=56.8, z=58.7}}
S.MAT_HALF = {x=20.3, z=11.65}
S.IMPERIAL = {guid='3a15c9', x=3.7, z=-73.1, hx=75.3, hz=25.8}
-- Where Buddy puts things: on a Rebel organiser, the hero sheet and its class deck; on the Imperial playmat, the class
-- deck and the agenda deck (well clear of Black's hand zone at z -102); the side mission deck and the story card
-- beside the mod's own decks (x 70, z 2 to -20).
S.SPOTS = {sheet={dx=-8, dz=0}, classDeck={dx=8, dz=0}, imperialClass={x=-40, z=-62}, agenda={x=-28, z=-62},
  side={x=62.5, z=-12.2}, story={x=62.5, z=-4.8}}
S.Y = 1.6
-- On each organiser (rotY 0, scale 6.45, 27 snap points), the slots by their local position as the mod's save has them:
-- the hero sheet slot is the big rectangle at the top centre (the one snap point with a rotation of its own). The class
-- deck is not Buddy's to place: the mod's Spawn brings it out beside the sheet.
S.SLOTS = {sheet={x=-0.03, z=-1.06}}
-- The mod's help menu lies over the hero sheets it lays out: Buddy moves it here once, to the right of the card rows
-- between the story decks' labels (z 15) and the Purple organiser (z 47). Nothing in the mod's script depends on where
-- the menu stands (Global only reads its tables), so it is not put back.
S.MENU_SPOT = {x=62, z=32}
-- Where Buddy puts the mod's unused laid-out cards that lie in the way of its map and board (position only, one pile):
-- north of the token row, between the Blue and Purple organisers, clear of the moved help menu.
S.PARK = {x=48, z=40}
S.EXPANSIONS = {'The Bespin Gambit', 'Return to Hoth', 'Jabbas Realm', 'Twin Shadows', 'Ally and Villain Packs',
  'Heart of the Empire', 'Tyrants of Lothal', 'IACP'}
local SETS = {['The Core Set']=true, ['Hero Cards']=true}
for _,n in ipairs(S.EXPANSIONS) do SETS[n] = true end
S.SETS = SETS
local SIDE = {['Red Side Missions']='red', ['Green Side Missions']='green', ['Grey Side Missions']='grey'}

local function norm(s) return string.lower(string.gsub(tostring(s or ''), '[^%w]', '')) end
S.norm = norm

local function cards() return IACampaignCards and IACampaignCards.core or {} end
local function names()
  local n = {hero={}, class={}, set={}, side={}, mission={}}
  for id,u in pairs(IATactics.UNITS) do if u.hero then n.hero[norm(u.name)] = id end end
  for id,c in pairs(cards().imperialClasses or {}) do n.class[norm(c.name)] = id end
  for _,set in ipairs(cards().agendaSets or {}) do n.set[norm(set.name)] = set.id end
  for _,sm in ipairs(cards().sideMissions or {}) do n.side[norm(sm.name)] = sm.mission end
  for id,m in pairs((IACampaigns and IACampaigns.core and IACampaigns.core.missions) or {}) do n.mission[norm(m.name)] = id end
  return n
end
S.names = names

function S.matAt(p)
  for colour,m in pairs(S.MATS) do
    if math.abs(p.x-m.x)<=S.MAT_HALF.x and math.abs(p.z-m.z)<=S.MAT_HALF.z then return colour end
  end
end
function S.onImperial(p) return math.abs(p.x-S.IMPERIAL.x)<=S.IMPERIAL.hx and math.abs(p.z-S.IMPERIAL.z)<=S.IMPERIAL.hz end

local function contentNames(obj)
  local out = {}
  local ok, list = pcall(function() return obj.getObjects() end)
  for _,c in ipairs(ok and list or {}) do out[#out+1] = {name=c.name or '', guid=c.guid} end
  return out
end
S.contentNames = contentNames

-- The areas Buddy's own pieces need once the mission starts: its grid and its board (set by the agent).
S.AREAS = {}
local function inAreas(p)
  for _,a in ipairs(S.AREAS) do if p.x>=a.x1 and p.x<=a.x2 and p.z>=a.z1 and p.z<=a.z2 then return true end end
end

-- How often a full scan of the table comes round while the setup is under way, in seconds. Between scans only what can
-- change is read: the hero sheets' positions (a person's drag), and the cached cards that stood in Buddy's areas.
S.RESCAN = 20
local function now(T) local ok, t = pcall(function() return T.now() end); return ok and tonumber(t) or 0 end

-- The full scan: every object on the table, classified once by its name and description (and decks' contents read
-- once). Seen live on 17 November 2026: doing this on every request pinned TTS at a core with every expansion laid
-- out, as each request runs on TTS's main thread.
local function scan(T, cache, own)
  local n = names()
  local items = {}
  for _,obj in ipairs(T.objects()) do
    local guid = T.guid(obj)
    local name, desc = obj.getName(), obj.getDescription()
    local deck = T.isDeck(obj)
    local key = norm(name)
    local it = nil
    if SIDE[desc] then
      local set = {}
      for _,c in ipairs(contentNames(obj)) do set[norm(c.name)] = c.guid end
      it = {kind='side', colour=SIDE[desc], names=set}
    elseif desc=='Story Cards' then
      local list = contentNames(obj)
      local core = false
      for _,c in ipairs(list) do if norm(c.name)=='aftermath' then core = true end end
      it = {kind='story', names=list, core=core}
    elseif desc=='Buddy: side mission deck' then it = {kind='sideDeck'}
    elseif desc=='Buddy: agenda deck' then it = {kind='agendaDeck'}
    elseif deck and n.hero[key] and desc=='Class Deck' then it = {kind='classDeck', id=n.hero[key]}
    elseif not deck and n.hero[key] and desc~='Class Deck' and (SETS[desc] or S.matAt(T.position(obj))) then it = {kind='hero', id=n.hero[key]}
    elseif deck and n.class[key] then it = {kind='class', id=n.class[key], imperial=S.onImperial(T.position(obj))}
    elseif deck and n.set[key] then it = {kind='agenda', id=n.set[key], imperial=S.onImperial(T.position(obj)), count=T.count(obj)}
    elseif not deck and SETS[desc] and string.match(obj.type or obj.tag or '', 'Tile') then it = {kind='unknown'}
    end
    -- Anything loose in Buddy's areas (the mod's laid-out cards) is watched between scans.
    local watch = false
    if not own[guid] then
      local p = T.position(obj)
      if inAreas(p) then
        local locked = false
        pcall(function() locked = obj.getLock() end)
        watch = not locked
      end
    end
    if it or watch then
      it = it or {kind='other'}
      it.guid, it.name, it.desc, it.watch = guid, name, desc, watch
      items[#items+1] = it
    end
  end
  cache.items, cache.at, cache.force = items, now(T), nil
end

-- A snapshot of the setup from the cache, scanning the table only when it must (see S.RESCAN). cache persists between
-- requests (the agent keeps it in its state); own: Buddy's own objects' GUIDs.
function S.read(T, own, cache)
  local snap = {phase='none', expansions={}, heroes={}, unknown={}, classes={}, agendas={}, story={}, side={}, onMat={},
    loose={}, looseGuids={}, looseKinds={}, mats=false, sideNames={}}
  for _,m in pairs(S.MATS) do if T.get(m.guid) then snap.mats = true end end
  local menu = T.get(S.MENU)
  if menu then
    snap.phase = 'choosing'
    local ok, buttons = pcall(function() return menu.getButtons() end)
    for _,b in ipairs(ok and buttons or {}) do
      local label = tostring(b.label or '')
      if string.find(label, 'Use Which Expansions', 1, true) then snap.phase = 'menu' end
      local tick, name = string.match(label, '^%[(.)%] (.+)$')
      if tick then snap.expansions[name] = tick=='X' end
    end
  elseif snap.mats then snap.phase = 'done' end
  if snap.phase=='none' then return snap end
  own = own or {}
  cache = cache or {}
  if not cache.items or cache.force or cache.phase~=snap.phase or now(T)-(cache.at or 0)>=S.RESCAN then
    scan(T, cache, own)
    cache.phase = snap.phase
  end
  for _,it in ipairs(cache.items) do
    local obj = T.get(it.guid)
    if not obj then cache.force = true -- gone (a deleted card, or merged into a deck): the next request scans again
    else
      local p = nil
      if it.kind=='hero' or it.kind=='unknown' or it.kind=='classDeck' or (it.watch and not own[it.guid]) then p = T.position(obj) end
      if it.kind=='hero' then
        local h = {id=it.id, name=it.name, guid=it.guid, mat=S.matAt(p)}
        snap.heroes[#snap.heroes+1] = h
        if h.mat then snap.onMat[h.mat] = h.id end
      elseif it.kind=='unknown' then
        snap.unknown[#snap.unknown+1] = it.name
        local mat = S.matAt(p)
        if mat then snap.onMat[mat] = snap.onMat[mat] or ('unknown:'..it.name) end
      elseif it.kind=='classDeck' then
        snap.classDecks = snap.classDecks or {}
        snap.classDecks[it.id] = {guid=it.guid, mat=S.matAt(p)}
      elseif it.kind=='class' then snap.classes[#snap.classes+1] = {id=it.id, name=it.name, guid=it.guid, imperial=it.imperial}
      elseif it.kind=='agenda' then snap.agendas[#snap.agendas+1] = {id=it.id, name=it.name, guid=it.guid, imperial=it.imperial, count=it.count}
      elseif it.kind=='story' then snap.story[#snap.story+1] = {guid=it.guid, names=it.names, core=it.core}
      elseif it.kind=='side' then snap.side[it.colour] = it.guid; snap.sideNames[it.colour] = it.names
      elseif it.kind=='sideDeck' then snap.sideDeck = it.guid
      elseif it.kind=='agendaDeck' then snap.agendaDeck = it.guid end
      if it.watch and p and inAreas(p) and not own[it.guid] then
        snap.loose[#snap.loose+1] = it.name~='' and it.name or it.desc
        snap.looseGuids[#snap.looseGuids+1] = it.guid
        snap.looseKinds[#snap.looseGuids] = it.kind
      end
    end
  end
  table.sort(snap.heroes, function(a, b) return a.id<b.id end)
  table.sort(snap.classes, function(a, b) return a.id<b.id end)
  table.sort(snap.agendas, function(a, b) return a.id<b.id end)
  return snap
end

local function find(list, id) for _,x in ipairs(list) do if x.id==id then return x end end end
S.find = find
local function at(spot, dx, dz) return {x=spot.x+(dx or 0), y=S.Y, z=spot.z+(dz or 0)} end

-- A slot on a seat's organiser, from the organiser's own snap points: the world position (positionToWorld) and the
-- rotation (the snap's plus the mat's). Without snap points it falls back to the slot's local position.
local function vec3(v) if type(v)=='table' then return {x=v.x or v[1] or 0, y=v.y or v[2] or 0, z=v.z or v[3] or 0} end end
-- The organisers don't move (they are locked), so a slot is worked out once and kept in cache (the setup's cache).
function S.slot(T, colour, which, cache)
  local key = colour..':'..which
  if cache and cache.slots and cache.slots[key] then return cache.slots[key].p, cache.slots[key].rotY end
  local m = S.MATS[colour]
  local mat = m and T.get(m.guid)
  local want = S.SLOTS[which]
  if not mat or not want then return nil end
  local best, bestD = nil, math.huge
  local ok, snaps = pcall(function() return mat.getSnapPoints() end)
  for _,sp in ipairs(ok and type(snaps)=='table' and snaps or {}) do
    local p = vec3(sp.position)
    local d = p and ((p.x-want.x)^2+(p.z-want.z)^2) or math.huge
    if d<bestD then best, bestD = sp, d end
  end
  local lp = best and vec3(best.position) or {x=want.x, y=0.15, z=want.z}
  local okW, w = pcall(function() return mat.positionToWorld({x=lp.x, y=lp.y, z=lp.z}) end)
  local world = okW and vec3(w) or nil
  if not world then world = {x=m.x+lp.x*6.45, y=0, z=m.z+lp.z*6.45} end
  local rotY = 0
  pcall(function() rotY = vec3(mat.getRotation()).y end)
  local srot = best and vec3(best.rotation)
  rotY = (rotY+(srot and srot.y or 0))%360
  local p = {x=world.x, y=math.max(world.y, 0.2)+1.2, z=world.z}
  if cache then cache.slots = cache.slots or {}; cache.slots[key] = {p=p, rotY=rotY} end
  return p, rotY
end

-- Is an object off its slot: more than a third of a unit away, or turned more than 5 degrees?
local function offSlot(T, obj, p, rotY)
  local q = T.position(obj)
  local r = vec3(obj.getRotation()) or {y=0}
  local turn = math.abs(((r.y-rotY)+180)%360-180)
  return math.abs(q.x-p.x)>0.33 or math.abs(q.z-p.z)>0.33 or turn>5
end

-- Has the mod not yet set this hero out? A hero sheet the mod has laid out carries one button, with the hero's name,
-- whose click function is the mod's Spawn (given when the card left its set's bag). Pressing it makes the hero's dice
-- and help buttons, spawns the figure and tokens, and brings the class deck out of the mod's class deck bag; after
-- that the Spawn button is gone.
local function hasSpawn(obj)
  local ok, buttons = pcall(function() return obj.getButtons() end)
  for _,b in ipairs(ok and type(buttons)=='table' and buttons or {}) do if b.click_function=='Spawn' then return true end end
  return false
end
S.hasSpawn = hasSpawn

-- A seat's hero sheet, as the mod expects it (The User's correction of 17 November 2026: the mod sets the hero out, not
-- Buddy). Returns moved (Buddy moved something), state:
--   'ready'    the mod has set the hero out (no Spawn button): left as it is, figure, tokens and buttons with it
--   'moved'    the sheet went into the organiser's hero sheet slot, unturned (a sheet anywhere on the organiser
--              already counts; this only tidies it, and only before Spawn, which places things around the sheet)
--   'returned' Buddy's own seat: a class deck Buddy had taken out of the mod's bag (before this correction) went back
--              in, as the mod's Spawn takes it only from there
--   'spawned'  Buddy's own seat: its sheet's button pressed (the mod's Spawn, as that seat's colour)
--   'waiting'  a person's sheet waits for them to press its button (or a sheet is still moving)
function S.seatHero(T, snap, colour, id, own, cache)
  local h = find(snap.heroes, id)
  local sheet = h and T.get(h.guid)
  if not sheet then return false, 'waiting' end
  if not hasSpawn(sheet) then return false, 'ready' end
  local p, rotY = S.slot(T, colour, 'sheet', cache)
  if not T.settled(sheet) then return false, 'waiting' end
  if p and offSlot(T, sheet, p, rotY) then T.place(sheet, p, rotY, false, true); return true, 'moved' end
  if not own then return false, 'waiting' end
  local cd = snap.classDecks and snap.classDecks[id]
  local deck = cd and T.get(cd.guid)
  local bag = T.get(S.CLASS_BAG)
  if deck and bag then
    if pcall(function() bag.putObject(deck) end) then return true, 'returned' end
  end
  if type(Spawn)~='function' then return false, 'noSpawn' end
  local ok = pcall(Spawn, sheet, colour, false)
  return ok, ok and 'spawned' or 'failed'
end

-- A Rebel Buddy's hero: its sheet into its organiser's hero sheet slot. The next request presses its button.
function S.placeHero(T, snap, colour, id, cache)
  local h = find(snap.heroes, id)
  if not h then return nil, 'its hero sheet is not on the table' end
  if h.mat and h.mat~=colour then return nil, 'that hero is on '..h.mat..'\'s organiser' end
  if not T.get(h.guid) then return nil, 'its hero sheet has gone' end
  local p, rotY = S.slot(T, colour, 'sheet', cache)
  local sheet = T.get(h.guid)
  if p and hasSpawn(sheet) then T.place(sheet, p, rotY, false, true) end
  return true
end

-- The mod's unused laid-out cards in the way of Buddy's map and board, moved aside onto one pile (S.PARK), position only:
-- an all-Buddy game has nobody to move them. Returns the names of the hero sheets moved, and how many other cards and
-- decks: those are only counted, never named, as an agenda set the Empire left out says something about those it chose.
function S.clearAreas(T, snap)
  local moved, agendas = {}, 0
  for i,guid in ipairs(snap.looseGuids or {}) do
    local obj = T.get(guid)
    if obj and T.settled(obj) then
      T.move(obj, {x=S.PARK.x, y=2+i*0.6, z=S.PARK.z})
      local kind = (snap.looseKinds or {})[i]
      if kind=='hero' or kind=='unknown' then moved[#moved+1] = snap.loose[i] else agendas = agendas+1 end
    end
  end
  return moved, agendas
end

-- The mod's help menu, out from over the laid-out hero sheets: position only, keeping its height, buttons and script.
function S.moveMenu(T)
  local menu = T.get(S.MENU)
  if not menu then return false end
  local p = T.position(menu)
  T.move(menu, {x=S.MENU_SPOT.x, y=p.y, z=S.MENU_SPOT.z})
  return true
end

-- The expansion ticks the menu shows: {{name=, on=, fn=}} in the menu's order, fn being the menu script's own toggle
-- (Menu<i>Press) that the tick's button runs.
local function ticks(menu)
  local ok, buttons = pcall(function() return menu.getButtons() end)
  local out = {}
  for _,b in ipairs(ok and buttons or {}) do
    local tick, name = string.match(tostring(b.label or ''), '^%[(.)%] (.+)$')
    if tick and SETS[name] then out[#out+1] = {name=name, on=tick=='X', fn=b.click_function} end
  end
  return out
end

-- A Core campaign on the mod's expansions menu: each ticked expansion unticked through the menu's own toggle (its
-- buttons are a sliver high, hard to click), then, once none is ticked, the menu's own Done, which lays the Core Set
-- out. The functions live in the menu's script, so they are called on it; each takes the menu as its object.
-- Returns ok, how many were unticked, and why not.
function S.untickAll(T)
  local menu = T.get(S.MENU)
  if not menu then return false, 0, 'the mod\'s expansions menu isn\'t on the table' end
  local n = 0
  for _,t in ipairs(ticks(menu)) do
    if t.on then
      if type(t.fn)~='string' or not pcall(function() menu.call(t.fn, menu) end) then return false, n, 'the mod\'s menu did not take '..t.name..'\'s tick' end
      n = n+1
    end
  end
  for _,t in ipairs(ticks(menu)) do
    if t.on then return false, n, t.name..' is still ticked on the mod\'s menu' end
  end
  return true, n
end

function S.pressMenuDone(T)
  local menu = T.get(S.MENU)
  if not menu then return false, 'the mod\'s expansions menu isn\'t on the table' end
  local ok, why = pcall(function() menu.call('Done', menu) end)
  if not ok then return false, 'the mod\'s Done did not run ('..tostring(why)..')' end
  return true
end

-- The Empire's class: its deck onto the Imperial playmat, face up (the basic card is open information).
function S.placeClass(T, snap, id)
  local c = find(snap.classes, id)
  if not c then return nil, 'that class deck is not on the table' end
  local obj = T.get(c.guid)
  if not obj then return nil, 'that class deck has gone' end
  T.place(obj, at(S.SPOTS.imperialClass), 0, false, true)
  return true
end

-- The agenda deck: the chosen sets made one face down deck and shuffled, and kept in the games master's fog of war (the
-- mod lays its own agenda decks face up in the open). Which sets they were is Black's to know; the table only shows
-- that the Empire built its deck. The fog zone is found at run time by its GUID from the profile (the zone is the mod's
-- own scripting trigger, not a shared card), falling back to the profile's recorded position.
function S.fogSpot(T)
  local g = IAProfile and IAProfile.gmArea or {}
  local zone = g.fog and T.get(g.fog)
  local p = zone and T.position(zone)
  if p and p.x and p.z then return {x=p.x, z=p.z} end
  return {x=g.x or 35.36, z=g.z or -70.61}
end
function S.placeAgenda(T, snap, ids)
  local list = {}
  local spot = S.fogSpot(T)
  for i,id in ipairs(ids) do
    local a = find(snap.agendas, id)
    local obj = a and T.get(a.guid)
    if not obj then return nil, 'the agenda set '..tostring(id)..' is not on the table' end
    T.place(obj, at(spot, 0, 0), 0, true, false)
    list[i] = obj
  end
  local deck = list[1]
  if group and #list>1 then
    local ok, made = pcall(group, list)
    if ok and type(made)=='table' and made[1] then deck = made[1] end
  end
  pcall(function() deck.setName('Agenda deck'); deck.setDescription('Buddy: agenda deck'); deck.shuffle() end)
  return true
end

-- The side mission deck, from the campaign record's own list: each card out of its colour's deck by name, face down
-- (grey ones are not shown to anyone), made one deck beside the mod's decks and shuffled.
function S.buildSideDeck(T, snap, ids)
  local K = cards()
  local deckOf, nameOf = {}, {}
  for _,sm in ipairs(K.sideMissions or {}) do deckOf[sm.mission] = sm.deck; nameOf[sm.mission] = sm.name end
  local taken = {}
  for _,id in ipairs(ids) do
    local colour = deckOf[id]
    local src = colour and snap.side[colour] and T.get(snap.side[colour])
    snap.sidePos = snap.sidePos or {}
    if src then snap.sidePos[colour] = T.position(src) end
    local card = nil
    for _,c in ipairs(src and T.isDeck(src) and contentNames(src) or {}) do
      if norm(c.name)==norm(nameOf[id]) and not card then
        local ok, got = pcall(function() return src.takeObject({guid=c.guid, position=at(S.SPOTS.side, 0, 0), rotation={x=0, y=0, z=180}, smooth=false}) end)
        if ok then card = got end
      end
    end
    -- A deck down to its last card is that card now, where the deck was.
    local p = snap.sidePos[colour]
    if not card and p then
      for _,obj in ipairs(T.objects()) do
        local q = T.position(obj)
        if not card and not T.isDeck(obj) and norm(obj.getName())==norm(nameOf[id]) and math.abs(q.x-p.x)<1.5 and math.abs(q.z-p.z)<1.5 then
          T.place(obj, at(S.SPOTS.side, 0, 0), 0, true, false)
          card = obj
        end
      end
    end
    if not src and not card then return nil, 'the '..tostring(colour)..' side mission deck is not on the table' end
    if not card then return nil, nameOf[id]..' is not in the '..colour..' side mission deck' end
    taken[#taken+1] = card
  end
  local deck = taken[1]
  if group and #taken>1 then
    local ok, made = pcall(group, taken)
    if ok and type(made)=='table' and made[1] then deck = made[1] end
  end
  pcall(function() deck.setName('Side mission deck'); deck.setDescription('Buddy: side mission deck'); deck.shuffle() end)
  return true
end

-- The mission's story card, out of the Core story deck and face up beside it.
function S.placeStory(T, snap, mission)
  local m = IACampaigns and IACampaigns.core and IACampaigns.core.missions[mission]
  local want = norm(m and m.name or mission)
  for _,deck in ipairs(snap.story) do
    local src = T.get(deck.guid)
    for _,c in ipairs(deck.names) do
      if src and norm(c.name)==want then
        local ok = pcall(function() src.takeObject({guid=c.guid, position=at(S.SPOTS.story, 0, 0), rotation={x=0, y=0, z=0}, smooth=true}) end)
        if ok then return true end
      end
    end
  end
  return nil, 'its story card is not in a story deck'
end

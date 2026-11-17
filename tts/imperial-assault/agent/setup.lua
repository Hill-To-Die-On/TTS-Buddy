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
-- the hero sheet slot is the big rectangle at the top centre (the one snap point with a rotation of its own), and the
-- class deck slot is the one at its top right, above the weapon slot (1.30, -0.65) whose icon the mat's image shows.
S.SLOTS = {sheet={x=-0.03, z=-1.06}, classDeck={x=1.30, z=-1.50}}
-- The mod's help menu lies over the hero sheets it lays out: Buddy moves it here once, to the right of the card rows
-- between the story decks' labels (z 15) and the Purple organiser (z 47). Nothing in the mod's script depends on where
-- the menu stands (Global only reads its tables), so it is not put back.
S.MENU_SPOT = {x=62, z=32}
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

function S.read(T, own)
  local snap = {phase='none', expansions={}, heroes={}, unknown={}, classes={}, agendas={}, story={}, side={}, onMat={},
    loose={}, mats=false}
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
  local n = names()
  own = own or {}
  for _,obj in ipairs(T.objects()) do
    local guid = T.guid(obj)
    local name, desc = obj.getName(), obj.getDescription()
    local p = T.position(obj)
    local deck = T.isDeck(obj)
    local key = norm(name)
    if SIDE[desc] then snap.side[SIDE[desc]] = guid
    elseif desc=='Story Cards' then
      local list = contentNames(obj)
      local core = false
      for _,c in ipairs(list) do if norm(c.name)=='aftermath' then core = true end end
      snap.story[#snap.story+1] = {guid=guid, names=list, core=core}
    elseif desc=='Buddy: side mission deck' then snap.sideDeck = guid
    elseif desc=='Buddy: agenda deck' then snap.agendaDeck = guid
    elseif deck and n.hero[key] and desc=='Class Deck' then
      snap.classDecks = snap.classDecks or {}
      snap.classDecks[n.hero[key]] = {guid=guid, mat=S.matAt(p)}
    elseif not deck and n.hero[key] and desc~='Class Deck' and (SETS[desc] or S.matAt(p)) then
      local h = {id=n.hero[key], name=name, guid=guid, mat=S.matAt(p)}
      snap.heroes[#snap.heroes+1] = h
      if h.mat then snap.onMat[h.mat] = h.id end
    elseif deck and n.class[key] then
      snap.classes[#snap.classes+1] = {id=n.class[key], name=name, guid=guid, imperial=S.onImperial(p)}
    elseif deck and n.set[key] then
      snap.agendas[#snap.agendas+1] = {id=n.set[key], name=name, guid=guid, imperial=S.onImperial(p), count=T.count(obj)}
    elseif not deck and SETS[desc] and string.match(obj.type or obj.tag or '', 'Tile') then
      snap.unknown[#snap.unknown+1] = name
      local mat = S.matAt(p)
      if mat then snap.onMat[mat] = snap.onMat[mat] or ('unknown:'..name) end
    end
    if inAreas(p) and not own[guid] then
      local locked = false
      pcall(function() locked = obj.getLock() end)
      if not locked then snap.loose[#snap.loose+1] = name~='' and name or desc end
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
function S.slot(T, colour, which)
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
  return {x=world.x, y=math.max(world.y, 0.2)+1.2, z=world.z}, rotY
end

-- Is an object off its slot: more than a third of a unit away, or turned more than 5 degrees?
local function offSlot(T, obj, p, rotY)
  local q = T.position(obj)
  local r = vec3(obj.getRotation()) or {y=0}
  local turn = math.abs(((r.y-rotY)+180)%360-180)
  return math.abs(q.x-p.x)>0.33 or math.abs(q.z-p.z)>0.33 or turn>5
end

-- Puts a seat's hero sheet (and, for Buddy's own seat, its class deck) into the organiser's slots when they are off
-- them. A sheet anywhere on the organiser already counts as that seat's hero; this only tidies it. Anything being held
-- or still moving is left alone. Returns true if it moved something.
function S.seatHero(T, snap, colour, id, own)
  local moved = false
  local h = find(snap.heroes, id)
  local sheet = h and T.get(h.guid)
  local p, rotY = S.slot(T, colour, 'sheet')
  if sheet and p and T.settled(sheet) and offSlot(T, sheet, p, rotY) then T.place(sheet, p, rotY, false, true); moved = true end
  if own then
    local cp, crot = S.slot(T, colour, 'classDeck')
    local cd = snap.classDecks and snap.classDecks[id]
    local deck = cd and T.get(cd.guid)
    if deck and cp and T.settled(deck) and offSlot(T, deck, cp, crot) then T.place(deck, cp, crot, false, true); moved = true
    elseif not deck and cp then
      local bag = T.get(S.CLASS_BAG)
      for _,c in ipairs(bag and contentNames(bag) or {}) do
        if h and norm(c.name)==norm(h.name) and not deck then
          local ok, got = pcall(function() return bag.takeObject({guid=c.guid, position=cp, rotation={x=0, y=crot, z=0}, smooth=true}) end)
          if ok then deck = got; moved = true end
        end
      end
    end
  end
  return moved
end

-- A Rebel Buddy's hero: its sheet into its organiser's hero sheet slot, and its class deck out of the mod's class deck
-- bag into the class deck slot.
function S.placeHero(T, snap, colour, id)
  local h = find(snap.heroes, id)
  if not h then return nil, 'its hero sheet is not on the table' end
  if h.mat and h.mat~=colour then return nil, 'that hero is on '..h.mat..'\'s organiser' end
  if not T.get(h.guid) then return nil, 'its hero sheet has gone' end
  S.seatHero(T, snap, colour, id, true)
  return true
end

-- The mod's help menu, out from over the laid-out hero sheets: position only, keeping its height, buttons and script.
function S.moveMenu(T)
  local menu = T.get(S.MENU)
  if not menu then return false end
  local p = T.position(menu)
  T.move(menu, {x=S.MENU_SPOT.x, y=p.y, z=S.MENU_SPOT.z})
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

-- The agenda deck: the chosen sets onto the Imperial playmat face down, made one deck and shuffled. Which sets they
-- were is Black's to know; the table only shows that the Empire built its deck.
function S.placeAgenda(T, snap, ids)
  local list = {}
  for i,id in ipairs(ids) do
    local a = find(snap.agendas, id)
    local obj = a and T.get(a.guid)
    if not obj then return nil, 'the agenda set '..tostring(id)..' is not on the table' end
    T.place(obj, at(S.SPOTS.agenda, 0, 0), 0, true, false)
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

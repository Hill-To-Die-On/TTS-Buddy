-- The Horrified table: checks the unpacked Universal Monsters table against the profile, and moves the mod's real
-- pieces to match the rules state. Positions come from the profile (measured) and HorrifiedData (board). The rules
-- state is the authority; the table follows it.
HorrifiedTable = {}
local HT = HorrifiedTable

HT.Y = 1.6          -- drop height for pieces on the board
HT.NEAR = 0.6       -- a piece this close to its spot is left alone
HT.SPACE_REACH = 2.4 -- a figure this close to a space's centre is in that space (reading a person's moves)

local function vec(x, y, z) return {x=x, y=y, z=z} end
local function dist(a, b) return math.sqrt((a.x-b.x)^2+(a.z-b.z)^2) end

-- Checking the table -------------------------------------------------------------------------------------------
-- Returns problems (plain sentences), the number of pieces found and the number looked for.
function HT.check(P, T)
  local problems, found, total = {}, 0, 0
  local function need(guid, what)
    total = total+1
    if T.get(guid) then found = found+1 else problems[#problems+1] = what..' ('..guid..') is not on the table.' end
  end
  need(P.board.guid, 'The Universal Monsters board')
  if #problems>0 then problems[1] = 'The Universal Monsters board (e866a5) is not on the table: unpack Universal Monsters first (right-click its bag, Play Universal).' end
  need(P.items.bag.guid, 'The item bag'); need(P.items.discard.guid, 'The item discard bin')
  need(P.decks.monster.guid, 'The Monster deck'); need(P.decks.perk.guid, 'The Perk deck')
  need(P.markers.terror.guid, 'The Terror marker'); need(P.markers.frenzy.guid, 'The Frenzy marker')
  for _,g in ipairs(P.dice.guids) do need(g, 'A die') end
  for name,h in pairs(P.heroes) do need(h.figure, 'The '..name..' figure') end
  for name,m in pairs(P.monsters) do need(m.figure, 'The '..(m.name or name)..' figure') end
  for _,v in ipairs(P.villagers) do need(v.guid, v.name) end
  local deck = T.get(P.decks.monster.guid)
  if deck and T.count(deck)~=P.decks.monster.cards then problems[#problems+1] = 'The Monster deck has '..T.count(deck)..' cards, not '..P.decks.monster.cards..': the game may have started already.' end
  local bag = T.get(P.items.bag.guid)
  local held = bag and #T.contents(bag)
  if bag and held~=P.items.bag.count then problems[#problems+1] = 'The item bag holds '..held..' Items, not '..P.items.bag.count..': the game may have started already.' end
  return problems, found, total
end

-- Positions ------------------------------------------------------------------------------------------------------
function HT.spacePos(P, D, space)
  local sp = D.board.spaces[space] or {}
  local loc = P.locations[space] or {}
  local x, z = sp.x or loc.x, sp.z or loc.z
  if not x then return nil end
  return {x=x, z=z}
end
-- Figures share a space without landing on one another: heroes and monsters on an outer ring, villagers inside.
local function ring(centre, index, count, radius)
  local a = (index-1)*2*math.pi/count
  return vec(centre.x+radius*math.cos(a), HT.Y, centre.z+radius*math.sin(a))
end
local HERO_SLOT = {archaeologist=1, courier=2, explorer=3, inspector=4, mayor=5, professor=6, scientist=7}
local MONSTER_SLOT = {dracula=8, mummy=9, frankenstein=10, bride=11, creature=12, wolfman=13, invisibleman=14}
function HT.heroSpot(P, D, hero, space) local c = HT.spacePos(P, D, space); return c and ring(c, HERO_SLOT[hero] or 1, 14, 1.15) end
function HT.monsterSpot(P, D, monster, space) local c = HT.spacePos(P, D, space); return c and ring(c, MONSTER_SLOT[monster] or 8, 14, 1.15) end
function HT.villagerSpot(P, D, index, space) local c = HT.spacePos(P, D, space); return c and ring(c, index, 10, 0.55) end
function HT.itemSpot(P, id) local t = P.itemTokens[id]; return t and vec(t.x, HT.Y, t.z) end
-- Beside a seat's badge, towards the middle of the table: a row for Items, another for Perks.
function HT.besideBadge(T, P, colour, row, k)
  local badge = T.get(P.seats[colour].badge)
  local b = badge and T.position(badge) or {x=0, z=0}
  local inward = {x=-b.x, z=-b.z}
  local len = math.sqrt(inward.x^2+inward.z^2); if len==0 then len = 1 end
  inward.x, inward.z = inward.x/len, inward.z/len
  local side = {x=-inward.z, z=inward.x}
  local out = 3+row*1.6
  local along = (k-1)*1.3-3
  return vec(b.x+inward.x*out+side.x*along, HT.Y, b.z+inward.z*out+side.z*along)
end
function HT.matSpot(T, P, monster, k)
  local m = P.monsters[monster]
  local mat = m and T.get(m.mat)
  local p = mat and T.position(mat) or {x=0, z=26}
  return vec(p.x-1.6+((k or 1)-1)*0.8, HT.Y, p.z-2.2)
end
function HT.terrorSpot(P, level) local t = P.terrorTrack[math.min(level, #P.terrorTrack-1)+1]; return vec(t.x, HT.Y, t.z) end

-- Moving pieces ----------------------------------------------------------------------------------------------------
local function at(T, obj, pos) return obj and dist(T.position(obj), pos)<=HT.NEAR end
local function put(T, obj, pos)
  if obj and pos and not at(T, obj, pos) then T.move(obj, pos); return true end
  return false
end
-- A token by GUID, wherever it is: loose on the table, or inside the item bag or the discard bin.
function HT.fetch(T, P, guid, pos)
  local obj = T.get(guid)
  if obj then return obj end
  for _,bagGuid in ipairs({P.items.bag.guid, P.items.discard.guid}) do
    local bag = T.get(bagGuid)
    if bag and T.contains(bag, guid) then return T.takeFrom(bag, guid, pos) end
  end
  return nil
end
-- A card by GUID: loose, or inside any deck on the table.
function HT.fetchCard(T, guid, pos)
  local obj = T.get(guid)
  if obj then return obj end
  for _,o in ipairs(T.objects()) do
    if T.isDeck(o) and T.contains(o, guid) then return T.takeFrom(o, guid, pos) end
  end
  return nil
end
local function stow(T, obj, container)
  if obj and container and T.contains(container, T.guid(obj))==false then T.putInto(container, obj) end
end

-- Moves every piece to where the rules state (or a snapshot from its log) says it is. Returns how many moved.
-- st.home holds where pieces stood before the game, for pieces that leave the board.
function HT.sync(st, T, P, D, s, snap)
  local moved = 0
  local function go(obj, pos) if put(T, obj, pos) then moved = moved+1 end end
  local heroes = snap and snap.heroes or {}
  for i,h in ipairs(s.heroes) do
    local space = snap and (heroes[i] or nil) or h.space
    local obj = T.get(P.heroes[h.id].figure)
    if space then go(obj, HT.heroSpot(P, D, h.id, space))
    else go(obj, HT.besideBadge(T, P, st.order[i], -1, 4)) end
  end
  for name,m in pairs(s.monsters) do
    local space = nil
    if snap then space = snap.monsters[name] or nil else space = m.space end
    local obj = T.get(P.monsters[name].figure)
    if space then go(obj, HT.monsterSpot(P, D, name, space))
    elseif m.defeated then go(obj, HT.matSpot(T, P, name, 6)) end
  end
  local villagers = snap and snap.villagers or s.villagers
  for k,v in ipairs(P.villagers) do
    local obj = T.get(v.guid)
    local space = villagers[v.name]
    if space then go(obj, HT.villagerSpot(P, D, k, space))
    elseif st.home[v.guid] then go(obj, st.home[v.guid]) end
  end
  local level = snap and snap.terror or s.terror
  go(T.get(P.markers.terror.guid), HT.terrorSpot(P, level))
  local frenzy = snap and snap.frenzy or s.frenzy
  if frenzy then go(T.get(P.markers.frenzy.guid), HT.matSpot(T, P, frenzy, 1)) end
  -- Items on the board (snapshots carry these too); the rest only when the whole state is synced.
  local onBoard = snap and snap.at or s.at
  for _,list in pairs(onBoard) do for _,id in ipairs(list) do
    local spot = HT.itemSpot(P, id)
    local obj = HT.fetch(T, P, P.itemTokens[id].guid, spot)
    if obj and T.faceDown(obj) then T.flip(obj) end
    go(obj, spot)
  end end
  if snap then return moved end
  for i,h in ipairs(s.heroes) do
    for k,id in ipairs(h.items) do
      local spot = HT.besideBadge(T, P, st.order[i], 0, k)
      go(HT.fetch(T, P, P.itemTokens[id].guid, spot), spot)
    end
    for k,card in ipairs(h.perks) do
      local spot = HT.besideBadge(T, P, st.order[i], 1, k)
      local obj = HT.fetchCard(T, st.cardGuid[card], spot)
      if obj and T.faceDown(obj) then T.flip(obj) end
      go(obj, spot)
    end
  end
  local k = 0
  for j,id in pairs(s.cureSpots) do if id then k = k+1; local spot = HT.matSpot(T, P, 'wolfman', j); go(HT.fetch(T, P, P.itemTokens[id].guid, spot), spot) end end
  for n,place in ipairs(D.evidence) do
    local id = s.evidence[place]
    if id then local spot = HT.matSpot(T, P, 'invisibleman', n); go(HT.fetch(T, P, P.itemTokens[id].guid, spot), spot) end
  end
  local discard, bag = T.get(P.items.discard.guid), T.get(P.items.bag.guid)
  for _,id in ipairs(s.discard) do local obj = T.get(P.itemTokens[id].guid); if obj then stow(T, obj, discard); moved = moved+1 end end
  for _,id in ipairs(s.bag) do local obj = T.get(P.itemTokens[id].guid); if obj then stow(T, obj, bag); moved = moved+1 end end
  -- Coffins: unsmashed ones at their places, smashed ones on Dracula's mat.
  if s.monsters.dracula then
    for n,place in ipairs(D.monsters.dracula.coffins) do
      local obj = T.get(P.monsterTokens.coffins.guids[n])
      if s.coffins[place] then
        local c = HT.spacePos(P, D, place); go(obj, c and vec(c.x+0.9, HT.Y, c.z-0.9))
      else go(obj, HT.matSpot(T, P, 'dracula', 1+n)) end
    end
  end
  -- Played Perks on the Perk discard; Monster cards drawn on the Monster discard, the latest on top, face up.
  for n,card in ipairs(s.perkDiscard) do
    local spot = vec(P.spots.perkDiscard.x, HT.Y+0.1*n, P.spots.perkDiscard.z)
    local obj = HT.fetchCard(T, st.cardGuid[card], spot)
    if obj and T.faceDown(obj) then T.flip(obj) end
    if obj and not at(T, obj, spot) then T.place(obj, spot, 180, false, false); moved = moved+1 end
  end
  for n,card in ipairs(s.monsterDiscard) do
    local spot = vec(P.spots.monsterDiscard.x, HT.Y+0.1*n, P.spots.monsterDiscard.z)
    local obj = HT.fetchCard(T, st.cardGuid[card], spot)
    if obj and not at(T, obj, spot) then T.place(obj, spot, 180, false, false); moved = moved+1 end
  end
  return moved
end

-- The mod's own dice, turned to show a roll the rules made. Faces are named Hit, Miss and Monster Power.
local FACE = {hit='Hit', blank='Miss', power='Monster Power'}
function HT.showDice(T, P, faces)
  for k,guid in ipairs(P.dice.guids) do
    local die = T.get(guid)
    if die then T.showFace(die, FACE[faces[k] or 'blank'] or 'Miss') end
  end
end

-- Reading a person's turn ---------------------------------------------------------------------------------------------
-- The space a figure stands in, if it is clearly in one.
function HT.spaceAt(P, D, pos)
  local best, bestD = nil, nil
  for name,sp in pairs(D.board.spaces) do
    local c = HT.spacePos(P, D, name)
    if c then local d = dist(pos, c); if not bestD or d<bestD then best, bestD = name, d end end
  end
  if bestD and bestD<=HT.SPACE_REACH then return best end
  return nil
end
-- What a person did with their pieces since the table last matched the rules: where their hero, the villagers and
-- the board's items are now. Items within reach of the seat's badge count as picked up.
function HT.read(st, T, P, D, s, i)
  local hero = s.heroes[i]
  local seen = {villagers={}, picked={}}
  local fig = T.get(P.heroes[hero.id].figure)
  seen.hero = fig and HT.spaceAt(P, D, T.position(fig))
  for _,v in ipairs(P.villagers) do
    if s.villagers[v.name] then local obj = T.get(v.guid); seen.villagers[v.name] = obj and HT.spaceAt(P, D, T.position(obj)) end
  end
  local badge = T.get(P.seats[st.order[i]].badge)
  local b = badge and T.position(badge)
  for space,list in pairs(s.at) do
    for _,id in ipairs(list) do
      local obj = T.get(P.itemTokens[id].guid)
      if obj and b and dist(T.position(obj), b)<=8 then seen.picked[#seen.picked+1] = {id=id, space=space} end
    end
  end
  return seen
end

-- Horrified, Universal Monsters: rules logic for one to five Heroes. Pure Lua with no TTS calls, like
-- tts/flamme-rouge/rules.lua. Game data (board, cards, mats) comes from HorrifiedData (tts/horrified/data.lua).
-- Trust: drafted. Written test-first from tts/horrified/rules-coverage.md; nothing here has been played yet.
--
-- State is plain data, so it can be saved. Hero actions go through H.act, Perks through H.playPerk and the Monster
-- Phase through H.monsterPhase. Choices the rules leave to the current player during the Monster Phase (ties,
-- attack targets, whether to block hits) are asked through opts.choose(kind, options, detail); the default takes
-- the first option. Dice come from opts.roll(n), which returns a list of 'hit', 'power' or 'blank'.
Horrified = {}
local H = Horrified

local WATER, FRENZY = 'water', 'frenzy'
local ALIASES = {Pricinct='Precinct'} -- two of the mod's item tokens spell the Precinct this way
local MAT_PLACE = {mummy='Museum', creature='Camp', wolfman='Laboratory', invisibleman='Precinct'}

local function data() return HorrifiedData end
local function copy(v) if type(v)~='table' then return v end local out = {} for k,x in pairs(v) do out[k] = copy(x) end return out end
local function shuffle(list) for i=#list,2,-1 do local j = math.random(i); list[i],list[j] = list[j],list[i] end end
local function indexOf(list, v) for i,x in ipairs(list) do if x==v then return i end end return nil end
local function removeValue(list, v) local i = indexOf(list, v); if i then table.remove(list, i) return true end return false end
local function sortedKeys(t) local out = {} for k in pairs(t) do out[#out+1] = k end table.sort(out, function(a,b) return tostring(a)<tostring(b) end) return out end
-- Each log entry carries where the pieces stood just after it, so a table can follow the Monster Phase step by step.
local function snapshot(s)
  local at = {}
  for space,list in pairs(s.at) do if #list>0 then local l = {} for i,id in ipairs(list) do l[i] = id end at[space] = l end end
  local heroes, monsters, villagers = {}, {}, {}
  for i,h in ipairs(s.heroes) do heroes[i] = h.space or false end
  for name,m in pairs(s.monsters) do monsters[name] = m.space or false end
  for name,space in pairs(s.villagers) do villagers[name] = space end
  return {heroes=heroes, monsters=monsters, villagers=villagers, at=at, terror=s.terror, frenzy=s.frenzy}
end
local function log(s, entry) entry.after = snapshot(s); s.lastLog[#s.lastLog+1] = entry end
local function over(s) return s.phase=='won' or s.phase=='lost' end

-- Board -------------------------------------------------------------------------------------------------------
local graphs = setmetatable({}, {__mode='k'})
local function graph(s)
  local g = graphs[s.board]
  if g then return g end
  g = {land={}, all={}}
  for name in pairs(s.board.spaces) do g.land[name] = {}; g.all[name] = {} end
  for _,p in ipairs(s.board.paths) do
    g.land[p[1]][#g.land[p[1]]+1] = p[2]; g.land[p[2]][#g.land[p[2]]+1] = p[1]
    g.all[p[1]][#g.all[p[1]]+1] = p[2]; g.all[p[2]][#g.all[p[2]]+1] = p[1]
  end
  for _,p in ipairs(s.board.waterPaths or {}) do g.all[p[1]][#g.all[p[1]]+1] = p[2]; g.all[p[2]][#g.all[p[2]]+1] = p[1] end
  for _,list in pairs(g.land) do table.sort(list) end
  for _,list in pairs(g.all) do table.sort(list) end
  graphs[s.board] = g
  return g
end
local function isWater(s, space) local sp = s.board.spaces[space]; return sp ~= nil and sp.kind==WATER end
local function exists(s, space) return s.board.spaces[space] ~= nil end
local function neighbours(s, space, water) local g = graph(s); return (water and g.all or g.land)[space] or {} end
local function adjacent(s, a, b, water) return indexOf(neighbours(s, a, water), b) ~= nil end
-- Steps from a space to every space it can reach. Only the Creature (water=true) uses water paths and spaces.
function H.distances(s, from, water)
  local dist, queue = {[from]=0}, {from}
  while #queue>0 do
    local at = table.remove(queue, 1)
    for _,n in ipairs(neighbours(s, at, water)) do
      if dist[n]==nil and (water or not isWater(s, n)) then dist[n] = dist[at]+1; queue[#queue+1] = n end
    end
  end
  return dist
end
-- A walk is a list of spaces after the start, each next to the one before.
local function validWalk(s, from, path, maxSteps, water)
  if type(path)~='table' or #path<1 or #path>maxSteps then return false end
  local at = from
  for _,step in ipairs(path) do
    if not adjacent(s, at, step, water) or (isWater(s, step) and not water) then return false end
    at = step
  end
  return true
end

-- Items -------------------------------------------------------------------------------------------------------
function H.addItem(s, spec)
  s.items[#s.items+1] = {name=spec.name, colour=spec.colour, strength=spec.strength, place=ALIASES[spec.place] or spec.place}
  return #s.items
end
local function placeItem(s, id) local place = s.items[id].place; s.at[place] = s.at[place] or {}; table.insert(s.at[place], id); return place end
local function drawItem(s)
  if #s.bag==0 then
    for _,id in ipairs(s.discard) do s.bag[#s.bag+1] = id end
    s.discard = {}
    if s.shuffleOn then shuffle(s.bag) end
  end
  if #s.bag==0 then return nil end
  local id = table.remove(s.bag, 1)
  log(s, {kind='item', item=id, place=placeItem(s, id)})
  return id
end
local function strength(s, heroIndex, id)
  local base = s.items[id].strength
  if base==nil then return nil end
  local hd = data().heroes[s.heroes[heroIndex].id]
  return base + ((hd and hd.passive=='plus-one') and 1 or 0)
end
-- The hero's own Items among ids, all different. Returns the list or nil.
local function owned(s, heroIndex, ids)
  if type(ids)~='table' or #ids==0 then return nil end
  local seen = {}
  for _,id in ipairs(ids) do
    if seen[id] or not indexOf(s.heroes[heroIndex].items, id) then return nil end
    seen[id] = true
  end
  return ids
end
-- Total strength of Items all of one colour; nil if any is the wrong colour or of unknown strength.
local function total(s, heroIndex, ids, colour)
  local sum = 0
  for _,id in ipairs(ids) do
    if s.items[id].colour~=colour then return nil end
    local n = strength(s, heroIndex, id); if n==nil then return nil end
    sum = sum+n
  end
  return sum
end
local function discardFrom(s, heroIndex, ids) for _,id in ipairs(ids) do removeValue(s.heroes[heroIndex].items, id); s.discard[#s.discard+1] = id end end

-- Perks -------------------------------------------------------------------------------------------------------
function H.perkOf(card) return data().perkCards[card] end
local function solo(s) return #s.heroes==1 end
local function drawPerk(s, heroIndex)
  while #s.perkDeck>0 do
    local card = table.remove(s.perkDeck, 1)
    local perk = data().perks[H.perkOf(card)]
    if solo(s) and perk and perk.needsTwo then s.perksOut[#s.perksOut+1] = card
    else table.insert(s.heroes[heroIndex].perks, card); return card end
  end
  return nil
end

-- Monsters, Terror and the end --------------------------------------------------------------------------------
local function inGame(s, name) local m = s.monsters[name]; return m ~= nil and not m.defeated end
function H.card(s, id) return (s.cards and s.cards[id]) or data().monsterCards[id] end
local function order(name) return data().monsters[name].order end
function H.passFrenzy(s)
  local current, best, lowest = order(s.frenzy), nil, nil
  for name in pairs(s.monsters) do
    if inGame(s, name) and name~='bride' and name~=s.frenzy then
      local o = order(name)
      if o>current and (best==nil or o<order(best)) then best = name end
      if lowest==nil or o<order(lowest) then lowest = name end
    end
  end
  s.frenzy = best or lowest or s.frenzy
end
local function checkWin(s)
  for name in pairs(s.monsters) do if inGame(s, name) then return end end
  s.phase = 'won'; s.reason = 'all monsters defeated'
end
local function addTerror(s, n)
  s.terror = s.terror+n
  if s.terror>=data().terrorTrack.skull and not over(s) then s.phase = 'lost'; s.reason = 'terror' end
end
local function defeatMonster(s, name)
  local names = (name=='frankenstein' or name=='bride') and {'frankenstein','bride'} or {name}
  local hadFrenzy = false
  for _,n in ipairs(names) do
    if s.monsters[n] then s.monsters[n].defeated = true; s.monsters[n].space = nil end
    if s.frenzy==n then hadFrenzy = true end
  end
  if hadFrenzy then H.passFrenzy(s) end
  if name=='wolfman' then for j,id in pairs(s.cureSpots) do if id then s.discard[#s.discard+1] = id end s.cureSpots[j] = false end s.hunted = nil end
  if name=='invisibleman' then for _,place in ipairs(sortedKeys(s.evidence)) do s.discard[#s.discard+1] = s.evidence[place] end s.evidence = {} end
  if name=='mummy' then s.soul = nil end
  if name=='dracula' then s.coffins = {} end
  log(s, {kind='defeated', monster=name})
  checkWin(s)
end
-- Frankenstein and the Bride in one space: defeated if both are taught, otherwise a rage.
local function checkMeet(s)
  if not (inGame(s, 'frankenstein') and inGame(s, 'bride')) then return end
  if s.monsters.frankenstein.space ~= s.monsters.bride.space then return end
  local M = data().monsters
  if s.humanity.frankenstein>=M.frankenstein.target and s.humanity.bride>=M.bride.target then defeatMonster(s, 'frankenstein'); return end
  s.monsters.frankenstein.space = M.frankenstein.start; s.monsters.bride.space = M.bride.start
  addTerror(s, 1)
  log(s, {kind='rage'})
end

-- Villagers ---------------------------------------------------------------------------------------------------
local function safeCheck(s, name)
  local space = s.villagers[name]
  if space and data().villagers[name]==space then
    s.villagers[name] = nil
    log(s, {kind='safe', villager=name})
    drawPerk(s, s.turn)
  end
end

-- Setup -------------------------------------------------------------------------------------------------------
local function heroActions(s, i) return data().heroes[s.heroes[i].id].actions end
function H.new(o)
  local D = data()
  assert(type(o)=='table' and type(o.heroes)=='table' and #o.heroes>=1 and #o.heroes<=5, 'one to five heroes')
  assert(type(o.monsters)=='table' and #o.monsters>=1, 'at least one monster')
  if o.seed then math.randomseed(o.seed) end
  local s = {revision=1, board=o.board or D.board, phase='hero', turn=1, terror=0, heroes={}, monsters={}, villagers={}, at={},
    items={}, bag={}, discard={}, perkDeck={}, perkDiscard={}, perksOut={}, monsterDeck={}, monsterDiscard={},
    coffins={}, smashed=0, boat=1, humanity={}, tablet={}, evidence={}, cureSpots={}, cards=o.cards, lastLog={}, shuffleOn=o.shuffle~=false}
  local at = o.at or {}
  local seenHero = {}
  for i,id in ipairs(o.heroes) do
    local hd = D.heroes[id]
    assert(type(hd)=='table' and hd.actions, 'unknown hero '..tostring(id))
    assert(not seenHero[id], id..' is in the game twice'); seenHero[id] = true
    assert(not (#o.heroes==1 and hd.notSolo), id..' cannot be played alone')
    s.heroes[i] = {id=id, space=(at.heroes and at.heroes[i]) or hd.start, items={}, perks={}}
  end
  for _,name in ipairs(o.monsters) do
    local md = D.monsters[name]
    assert(md and name~='bride', 'unknown monster '..tostring(name)..' (the Bride comes with Frankenstein)')
    s.monsters[name] = {space=md.start}
    if name=='frankenstein' then s.monsters.bride = {space=D.monsters.bride.start}; s.humanity = {frankenstein=0, bride=0} end
  end
  for name,space in pairs(at.monsters or {}) do s.monsters[name].space = space end
  if s.monsters.dracula then for _,place in ipairs(D.monsters.dracula.coffins) do s.coffins[place] = true end end
  if s.monsters.wolfman then for j=1,#D.cureSpots do s.cureSpots[j] = false end end
  if s.monsters.mummy then
    if o.scarabs then s.tablet = copy(o.scarabs)
    else
      local low, high = {1,2,3}, {4,5,6}
      if s.shuffleOn then shuffle(low); shuffle(high) end
      for k=1,3 do s.tablet[tostring(k+3)] = {n=low[k], up=true}; s.tablet[tostring(k)] = {n=high[k], up=true} end
    end
  end
  s.frenzy = nil
  for name in pairs(s.monsters) do if name~='bride' and (s.frenzy==nil or order(name)<order(s.frenzy)) then s.frenzy = name end end
  for name,space in pairs(at.villagers or {}) do s.villagers[name] = space end
  for _,spec in ipairs(o.items or {}) do s.bag[#s.bag+1] = H.addItem(s, spec) end
  for _,space in ipairs(sortedKeys(o.boardItems or {})) do
    for _,spec in ipairs(o.boardItems[space]) do local id = H.addItem(s, spec); s.at[space] = s.at[space] or {}; table.insert(s.at[space], id) end
  end
  for i,specs in pairs(o.heroItems or {}) do for _,spec in ipairs(specs) do table.insert(s.heroes[i].items, H.addItem(s, spec)) end end
  if s.shuffleOn then shuffle(s.bag) end
  for _=1,(o.startItems or 12) do drawItem(s) end
  -- Decks draw from the front. Given decks keep their order unless shuffled; the defaults are every card ID.
  local function deck(given, all)
    local out = {}
    for _,id in ipairs(given or sortedKeys(all)) do out[#out+1] = id end
    if s.shuffleOn then shuffle(out) end
    return out
  end
  s.monsterDeck = deck(o.monsterDeck, D.monsterCards); s.perkDeck = deck(o.perkDeck, D.perkCards)
  if solo(s) then s.terror = D.terrorTrack.soloStart end
  for i=1,#s.heroes do drawPerk(s, i) end
  s.actions = heroActions(s, 1)
  return s
end

-- Hero Phase --------------------------------------------------------------------------------------------------
local function current(s) return s.heroes[s.turn] end
local function moveVillagersWith(s, names, from, to)
  for _,name in ipairs(names or {}) do if s.villagers[name]==from then s.villagers[name] = to end end
end
local function checkVillagers(s, names) for _,name in ipairs(names or {}) do safeCheck(s, name) end end
local function villagersAt(s, names, space)
  for _,name in ipairs(names or {}) do if s.villagers[name]~=space then return false end end
  return true
end
-- Walk a Hero along a path, taking the named Villagers along; each step can bring a Villager home.
local function walkHero(s, heroIndex, path, with)
  local hero = s.heroes[heroIndex]
  for _,step in ipairs(path) do
    moveVillagersWith(s, with, hero.space, step)
    hero.space = step
    checkVillagers(s, with)
  end
end
local function heroesAt(s, space, except)
  local out = {}
  for i,h in ipairs(s.heroes) do if h.space==space and i~=except then out[#out+1] = i end end
  return out
end
local function monsterAt(s, space)
  for name,m in pairs(s.monsters) do if inGame(s, name) and m.space==space then return name end end
  return nil
end

local advance, defeat, special = {}, {}, {}

advance.dracula = function(s, i, a)
  local hero = s.heroes[i]
  if not s.coffins[hero.space] then return false, 'no coffin here' end
  local ids = owned(s, i, a.items); if not ids then return false, 'not your Items' end
  local sum = total(s, i, ids, 'red'); if not sum or sum<6 then return false, 'needs red Items worth 6' end
  return true, function() discardFrom(s, i, ids); s.coffins[hero.space] = nil; s.smashed = s.smashed+1 end
end
advance.mummy = function(s, i, a)
  local ids = owned(s, i, {a.item}); if not ids then return false, 'not your Item' end
  if s.items[a.item].colour~='yellow' then return false, 'needs a yellow Item' end
  local n = strength(s, i, a.item); if not n then return false, 'unknown strength' end
  local moves = a.moves or {}
  if #moves>n then return false, 'more moves than the Item\'s strength' end
  local tablet = copy(s.tablet)
  local grooves = data().tablet.grooves
  local function joined(x, y) for _,g in ipairs(grooves) do if (g[1]==x and g[2]==y) or (g[1]==y and g[2]==x) then return true end end return false end
  for _,mv in ipairs(moves) do
    if mv.flip then
      local sc = tablet[mv.flip]; if not sc or sc.up then return false, 'nothing face down there' end
      sc.up = true
    elseif mv.slide then
      local from, to = mv.slide[1], mv.slide[2]
      local sc = tablet[from]
      if not sc or not sc.up then return false, 'only a face-up scarab slides' end
      if tablet[to] or not joined(from, to) then return false, 'no empty spot along a groove' end
      tablet[to] = sc; tablet[from] = nil
    else return false, 'unknown scarab move' end
  end
  return true, function() discardFrom(s, i, ids); s.tablet = tablet end
end
local function teach(name, colour)
  return function(s, i, a)
    local hero, m = s.heroes[i], s.monsters[name]
    if hero.space~=m.space then return false, 'the Hero must be in its space' end
    local ids = owned(s, i, {a.item}); if not ids then return false, 'not your Item' end
    if s.items[a.item].colour~=colour then return false, 'needs a '..colour..' Item' end
    local n = strength(s, i, a.item); if not n then return false, 'unknown strength' end
    if a.path and not validWalk(s, m.space, a.path, n, false) then return false, 'it may move up to the Item\'s strength along paths' end
    return true, function()
      discardFrom(s, i, ids); s.humanity[name] = s.humanity[name]+n
      for _,step in ipairs(a.path or {}) do m.space = step end
      checkMeet(s)
    end
  end
end
advance.frankenstein = teach('frankenstein', 'yellow')
advance.bride = teach('bride', 'blue')
advance.creature = function(s, i, a)
  local ids = owned(s, i, {a.item}); if not ids then return false, 'needs exactly one of your Items' end
  if a.items then return false, 'one Item per Advance' end
  local colour, path = s.items[a.item].colour, data().boatPath
  for k=s.boat+1,#path do
    if path[k]==colour then return true, function() discardFrom(s, i, ids); s.boat = k end end
  end
  return false, 'no cross of that colour ahead'
end
advance.wolfman = function(s, i, a)
  local ids = owned(s, i, {a.item}); if not ids then return false, 'not your Item' end
  if s.items[a.item].colour~='blue' then return false, 'needs a blue Item' end
  local n = strength(s, i, a.item); if not n then return false, 'unknown strength' end
  for j,want in ipairs(data().cureSpots) do
    if want==n and not s.cureSpots[j] and (a.spot==nil or a.spot==j) then
      return true, function()
        removeValue(s.heroes[i].items, a.item); s.cureSpots[j] = a.item
        for k=1,#data().cureSpots do if not s.cureSpots[k] then return end end
        current(s).cure = true; log(s, {kind='cure', hero=s.turn})
      end
    end
  end
  return false, 'no empty spot of that strength'
end
advance.invisibleman = function(s, i, a)
  local ids = owned(s, i, {a.item}); if not ids then return false, 'not your Item' end
  local place = s.items[a.item].place
  if not indexOf(data().evidence, place) or s.evidence[place] then return false, 'no empty spot for an Item from there' end
  return true, function() removeValue(s.heroes[i].items, a.item); s.evidence[place] = a.item end
end

local function wide(colour, need, ready)
  return function(s, i, a)
    if not ready(s) then return false, 'the task is not done' end
    local ids = owned(s, i, a.items); if not ids then return false, 'not your Items' end
    local sum = total(s, i, ids, colour); if not sum or sum<need then return false, 'needs '..colour..' Items worth '..need end
    return true, function() discardFrom(s, i, ids) end
  end
end
defeat.dracula = wide('yellow', 6, function(s) return s.smashed>=#data().monsters.dracula.coffins end)
defeat.mummy = wide('red', 9, function(s)
  for k=1,6 do local sc = s.tablet[tostring(k)]; if not sc or sc.n~=k or not sc.up then return false end end
  return true
end)
defeat.invisibleman = wide('red', 9, function(s) local n = 0 for _ in pairs(s.evidence) do n = n+1 end return n>=#data().evidence end)
defeat.wolfman = function(s, i, a)
  if not s.heroes[i].cure then return false, 'needs the Cure' end
  local ok, apply = wide('red', 6, function() return true end)(s, i, a)
  if not ok then return false, apply end
  return true, function() apply(); s.heroes[i].cure = nil end
end
defeat.creature = function(s, i, a)
  if s.boat~=#data().boatPath then return false, 'the boat is not on the Lair' end
  local ids = owned(s, i, a.items); if not ids or #ids~=3 then return false, 'one red, one blue and one yellow Item' end
  local got = {}
  for _,id in ipairs(ids) do got[s.items[id].colour] = true end
  if not (got.red and got.blue and got.yellow) then return false, 'one red, one blue and one yellow Item' end
  return true, function() discardFrom(s, i, ids) end
end

special['pickup-adjacent'] = function(s, i, a)
  local hero = s.heroes[i]
  if not a.from or not adjacent(s, hero.space, a.from, false) then return false, 'only from a space next door' end
  local here = s.at[a.from] or {}
  if #here==0 then return false, 'no Items there' end
  return true, function() for _,id in ipairs(here) do table.insert(hero.items, id) end s.at[a.from] = {} end
end
special['join-hero'] = function(s, i, a)
  if not a.to or #heroesAt(s, a.to, i)==0 then return false, 'only to a space with another Hero' end
  return true, function() s.heroes[i].space = a.to end
end
special['go-anywhere'] = function(s, i, a)
  if not a.to or not exists(s, a.to) or isWater(s, a.to) then return false, 'any space that is not water' end
  return true, function() s.heroes[i].space = a.to end
end
special['go-to-monster'] = function(s, i, a)
  if not a.to or not exists(s, a.to) or isWater(s, a.to) or not monsterAt(s, a.to) then return false, 'a non-water space with a Monster' end
  return true, function() s.heroes[i].space = a.to end
end
special['nudge'] = function(s, i, a)
  if a.villager then
    local from = s.villagers[a.villager]
    if not from or not adjacent(s, from, a.to, false) or isWater(s, a.to) then return false, 'one space along a path' end
    return true, function() s.villagers[a.villager] = a.to; safeCheck(s, a.villager) end
  end
  local target = s.heroes[a.hero or 0]
  if not target or not target.space or not adjacent(s, target.space, a.to, false) or isWater(s, a.to) then return false, 'one space along a path' end
  if a.hero~=i and not a.consent then return false, 'needs that player\'s yes' end
  return true, function() target.space = a.to end
end

local function plan(s, a)
  local i, hero = s.turn, current(s)
  if a.type=='move' then
    if not adjacent(s, hero.space, a.to, false) or isWater(s, a.to) then return false, 'only to a space next door, never water' end
    if not villagersAt(s, a.with, hero.space) then return false, 'only Villagers in your space come along' end
    return true, function() walkHero(s, i, {a.to}, a.with) end
  elseif a.type=='guide' then
    local from = s.villagers[a.villager]
    if not from or isWater(s, a.to) then return false, 'no such Villager, or into water' end
    local outward = from==hero.space and adjacent(s, from, a.to, false)
    local inward = a.to==hero.space and adjacent(s, from, hero.space, false)
    if not (outward or inward) then return false, 'one space, from your space or into it' end
    return true, function() s.villagers[a.villager] = a.to; safeCheck(s, a.villager) end
  elseif a.type=='pickup' then
    local here = s.at[hero.space] or {}
    local take = a.items or here
    if #take==0 then return false, 'no Items here' end
    for _,id in ipairs(take) do if not indexOf(here, id) then return false, 'not here' end end
    return true, function() local list = {} for _,id in ipairs(take) do list[#list+1] = id end for _,id in ipairs(list) do removeValue(here, id); table.insert(hero.items, id) end end
  elseif a.type=='share' then
    local from, to = s.heroes[a.from or 0], s.heroes[a.to or 0]
    if not from or not to or from==to or from.space~=hero.space or to.space~=hero.space then return false, 'both Heroes must be in your space' end
    if a.from~=i and not a.consent then return false, 'needs that player\'s yes' end
    local ids = a.items or {}
    if #ids==0 and not a.cure then return false, 'nothing to share' end
    if #ids>0 and not owned(s, a.from, ids) then return false, 'not their Items' end
    if a.cure and not from.cure then return false, 'no Cure to share' end
    return true, function()
      for _,id in ipairs(ids) do removeValue(from.items, id); table.insert(to.items, id) end
      if a.cure then from.cure = nil; to.cure = true end
    end
  elseif a.type=='advance' or a.type=='defeat' then
    if not inGame(s, a.monster or '') then return false, 'that Monster is not in the game' end
    local place = MAT_PLACE[a.monster]
    if a.type=='advance' and place and hero.space~=place then return false, 'only at the '..place end
    if a.type=='defeat' and (a.monster=='frankenstein' or a.monster=='bride') then return false, 'they are defeated when they meet, taught' end
    if a.type=='defeat' and hero.space~=s.monsters[a.monster].space then return false, 'the Hero must be in its space' end
    local rule = (a.type=='advance' and advance or defeat)[a.monster]
    local ok, apply = rule(s, i, a)
    if not ok then return false, apply end
    if a.type=='defeat' then return true, function() apply(); defeatMonster(s, a.monster) end end
    return true, apply
  elseif a.type=='special' then
    local rule = special[data().heroes[hero.id].special or '']
    if not rule then return false, 'no special action' end
    return rule(s, i, a)
  end
  return false, 'unknown action'
end

-- Whether an action is allowed now, without doing it.
function H.check(s, a)
  if s.phase~='hero' then return false, 'not the Hero Phase' end
  if type(a)~='table' then return false, 'no action' end
  if a.type=='end' then return true end
  if s.actions<=0 then return false, 'no actions left' end
  local ok, why = plan(s, a)
  if ok then return true end
  return false, why
end
-- The Hero whose player must agree to an action: taking another Hero's Items, or the Professor moving another Hero.
function H.consentFrom(s, a)
  if a.type=='share' and a.from~=s.turn then return a.from end
  if a.type=='special' and a.hero and a.hero~=s.turn then return a.hero end
  return nil
end

function H.act(s, a)
  if s.phase~='hero' then return false, 'not the Hero Phase' end
  if type(a)~='table' then return false, 'no action' end
  if a.type=='end' then s.phase = 'monster'; s.revision = s.revision+1; return true end
  if s.actions<=0 then return false, 'no actions left' end
  local ok, apply = plan(s, a)
  if not ok then return false, apply end
  s.actions = s.actions-1
  apply()
  s.revision = s.revision+1
  return true
end

-- Perks ---------------------------------------------------------------------------------------------------------
local function monsterWalk(s, name, path, maxSteps)
  return inGame(s, name) and validWalk(s, s.monsters[name].space, path, maxSteps, name=='creature')
end
local function placeable(s, name, space) return inGame(s, name) and exists(s, space) and (name=='creature' or not isWater(s, space)) end
local perk = {}
perk.dawn = function(s) return true, function() s.skipMonster = true; drawItem(s); drawItem(s) end end
perk.night = function(s) return true, function() s.actions = s.actions+2 end end
perk.taxi = function(s, seat, a)
  local h = a.hero or seat
  if not s.heroes[h] or not exists(s, a.to or '') or isWater(s, a.to) then return false, 'a non-water space' end
  return true, function() s.heroes[h].space = a.to end, h
end
perk.rush = function(s, seat, a)
  local h = a.hero or seat
  local hero = s.heroes[h]
  if not hero or not hero.space or not validWalk(s, hero.space, a.path, 4, false) then return false, 'up to 4 spaces along paths' end
  if not villagersAt(s, a.with, hero.space) then return false, 'only Villagers in that space come along' end
  return true, function() walkHero(s, h, a.path, a.with) end, h
end
perk.hurry = function(s, seat, a)
  local moved = {}
  for h,path in pairs(a.paths or {}) do
    local hero = s.heroes[h]
    if not hero or not hero.space or not validWalk(s, hero.space, path, 2, false) then return false, 'each Hero up to 2 spaces' end
    moved[#moved+1] = h
  end
  return true, function() for _,h in ipairs(moved) do walkHero(s, h, a.paths[h], (a.with or {})[h]) end end, moved
end
perk.overstock = function(s) return true, function() for _=1,#s.heroes do drawItem(s) end end end
perk.delivery = function(s, seat, a)
  if not s.heroes[a.from or 0] or not s.heroes[a.to or 0] or a.from==a.to then return false, 'one Hero to another' end
  local ids = owned(s, a.from, a.items); if not ids then return false, 'nothing to hand over' end
  return true, function() for _,id in ipairs(ids) do removeValue(s.heroes[a.from].items, id); table.insert(s.heroes[a.to].items, id) end end, a.from
end
perk.gather = function(s, seat, a)
  if not a.space or #heroesAt(s, a.space)==0 then return false, 'a space with a Hero in it' end
  for _,h in ipairs(a.heroes or {}) do if not s.heroes[h] then return false, 'no such Hero' end end
  return true, function() for _,h in ipairs(a.heroes or {}) do s.heroes[h].space = a.space end end, a.heroes
end
perk.repel = function(s, seat, a)
  for name,path in pairs(a.paths or {}) do if not monsterWalk(s, name, path, 2) then return false, 'each Monster up to 2 spaces' end end
  return true, function()
    for _,name in ipairs(sortedKeys(a.paths or {})) do for _,step in ipairs(a.paths[name]) do s.monsters[name].space = step end end
    checkMeet(s)
  end
end
local function placeOrMove(s, seat, a, key)
  local who = (data().perks[key].alsoBride and a.who) or data().perks[key].monster
  if a.who and a.who~=who then return false, 'not that Monster' end
  if a.place then
    if not placeable(s, who, a.place) then return false, 'that Monster cannot be put there' end
    return true, function() s.monsters[who].space = a.place; checkMeet(s) end
  end
  if a.move then
    if not monsterWalk(s, a.move, a.path, 3) then return false, 'up to 3 spaces along its paths' end
    return true, function() for _,step in ipairs(a.path) do s.monsters[a.move].space = step end checkMeet(s) end
  end
  return false, 'put or move'
end

-- Works out a Perk: ok, then the function that does it (or the reason it can't), and the other Heroes it moves or
-- takes from (each needs their player's yes).
local function planPerk(s, seat, index, a)
  if s.phase~='hero' then return false, 'Perks are played in a Hero Phase' end
  local hero = s.heroes[seat]
  local card = hero and hero.perks[index]
  if not card then return false, 'no such Perk' end
  local key = H.perkOf(card)
  local rule = perk[key]
  local ok, apply, touched = nil, nil, nil
  if rule then ok, apply, touched = rule(s, seat, a) elseif data().perks[key] then ok, apply = placeOrMove(s, seat, a, key) else return false, 'unknown Perk' end
  if not ok then return false, apply end
  local others = {}
  for _,h in ipairs(type(touched)=='table' and touched or {touched}) do if h~=seat then others[#others+1] = h end end
  return true, apply, others
end
-- The other Heroes a Perk would move or take from (a list, perhaps empty), or nil and the reason it isn't allowed.
function H.checkPerk(s, seat, index, a)
  local ok, why, others = planPerk(s, seat, index, a or {})
  if not ok then return nil, why end
  return others
end

function H.playPerk(s, seat, index, a)
  a = a or {}
  local ok, apply, others = planPerk(s, seat, index, a)
  if not ok then return false, apply end
  if #others>0 and not a.consent then return false, 'needs that player\'s yes' end
  local hero = s.heroes[seat]
  local card = hero.perks[index]
  table.remove(hero.perks, index)
  s.perkDiscard[#s.perkDiscard+1] = card
  apply()
  s.revision = s.revision+1
  return true
end

-- Monster Phase -------------------------------------------------------------------------------------------------
local function people(s)
  local out = {}
  for i,h in ipairs(s.heroes) do if h.space then out[#out+1] = {hero=i, space=h.space} end end
  for _,name in ipairs(sortedKeys(s.villagers)) do out[#out+1] = {villager=name, space=s.villagers[name]} end
  return out
end
local function personSpace(s, p) if p.hero then return s.heroes[p.hero].space end return s.villagers[p.villager] end
local function anyoneAt(s, space) for _,p in ipairs(people(s)) do if p.space==space then return true end end return false end
-- One step at a time along a shortest route to target, the current player choosing between equal routes.
local function walkToward(s, ctx, from, target, steps, water, stopAtPeople)
  local at = from
  for _=1,steps do
    if at==target then break end
    local dist = H.distances(s, target, water)
    if dist[at]==nil then break end
    local options = {}
    for _,n in ipairs(neighbours(s, at, water)) do if dist[n]==dist[at]-1 and (water or not isWater(s, n)) then options[#options+1] = n end end
    if #options==0 then break end
    at = #options>1 and ctx.choose('path', options, {from=at, to=target}) or options[1]
    if stopAtPeople and anyoneAt(s, at) then break end
  end
  return at
end
local function moveMonster(s, ctx, name, toward, steps, stopAtPeople)
  local m = s.monsters[name]
  m.space = walkToward(s, ctx, m.space, toward, steps, name=='creature', stopAtPeople)
  if name=='frankenstein' or name=='bride' then checkMeet(s) end
end
local function closestPerson(s, ctx, name)
  local dist = H.distances(s, s.monsters[name].space, name=='creature')
  local best, ties = nil, {}
  for _,p in ipairs(people(s)) do
    local d = dist[p.space]
    if d then
      if best==nil or d<best then best = d; ties = {p}
      elseif d==best then ties[#ties+1] = p end
    end
  end
  local heroes = {}
  for _,p in ipairs(ties) do if p.hero then heroes[#heroes+1] = p end end
  if #heroes>0 then ties = heroes end
  if #ties==0 then return nil end
  return #ties>1 and ctx.choose('chase', ties, {monster=name}) or ties[1]
end
local function defeatHero(s, i)
  s.heroes[i].space = nil
  addTerror(s, 1)
  log(s, {kind='hero-defeated', hero=i})
end
local function weakestFirst(s, list)
  local out = {} for _,id in ipairs(list) do out[#out+1] = id end
  table.sort(out, function(a,b) return (s.items[a].strength or 0)<(s.items[b].strength or 0) end)
  return out
end
local function hit(s, ctx, p, n)
  if n<=0 or over(s) then return end
  if p.villager then
    if s.villagers[p.villager] then s.villagers[p.villager] = nil; addTerror(s, 1); log(s, {kind='villager-defeated', villager=p.villager}) end
    return
  end
  local hero = s.heroes[p.hero]
  if not hero.space then return end
  -- The player blocks by discarding one Item per hit: the chooser answers 'block' (the weakest go), a list of the
  -- Items to discard, or 'yield'.
  local pick = #hero.items>=n and ctx.choose('block', {'block','yield'}, {hero=p.hero, hits=n}) or 'yield'
  local spend = nil
  if pick=='block' then spend = weakestFirst(s, hero.items)
  elseif type(pick)=='table' and #pick==n and owned(s, p.hero, pick) then spend = pick end
  if spend then
    for k=1,n do removeValue(hero.items, spend[k]); s.discard[#s.discard+1] = spend[k] end
    log(s, {kind='blocked', hero=p.hero, hits=n})
    return
  end
  defeatHero(s, p.hero)
end
local function closestVillager(s, ctx, from)
  local dist = H.distances(s, from, false)
  local best, ties = nil, {}
  for _,name in ipairs(sortedKeys(s.villagers)) do
    local d = dist[s.villagers[name]]
    if d then if best==nil or d<best then best = d; ties = {name} elseif d==best then ties[#ties+1] = name end end
  end
  if #ties==0 then return nil end
  return #ties>1 and ctx.choose('stalk', ties, {}) or ties[1]
end
local powers = {}
powers.dracula = function(s, ctx, name, n)
  local hero = current(s)
  if hero.space then hero.space = s.monsters.dracula.space end
end
powers.mummy = function(s, ctx, name, n)
  for _=1,n do
    local low = nil
    for _,spot in ipairs(data().tablet.spots) do local sc = s.tablet[spot]; if sc and sc.up and (low==nil or sc.n<s.tablet[low].n) then low = spot end end
    if low then s.tablet[low].up = false end
  end
end
local function brideComes(s, ctx, name, n)
  if inGame(s, 'bride') then moveMonster(s, ctx, 'bride', s.monsters.frankenstein.space, n, false) end
end
powers.frankenstein, powers.bride = brideComes, brideComes
powers.creature = function(s, ctx, name, n) s.boat = math.max(1, s.boat-n) end
powers.invisibleman = function(s, ctx, name, n)
  local v = closestVillager(s, ctx, s.monsters.invisibleman.space)
  if v then moveMonster(s, ctx, 'invisibleman', s.villagers[v], 2*n, false) end
end
local function attack(s, ctx, name, dice)
  local space = s.monsters[name].space
  local here = {}
  for _,p in ipairs(people(s)) do if p.space==space then here[#here+1] = p end end
  if #here==0 then return end
  local targets = {}
  for _,p in ipairs(here) do if p.hero then targets[#targets+1] = p end end
  if #targets==0 then targets = here end
  local target = #targets>1 and ctx.choose('target', targets, {monster=name}) or targets[1]
  local faces = ctx.roll(dice)
  local hits, power = 0, 0
  for _,f in ipairs(faces) do local face = string.lower(f); if face=='hit' then hits = hits+1 elseif face=='power' then power = power+1 end end
  log(s, {kind='attack', monster=name, target=target, hits=hits, powers=power, faces=faces})
  hit(s, ctx, target, hits + (name=='wolfman' and power or 0))
  if name=='wolfman' then
    for _,p in ipairs(here) do if p~=target then hit(s, ctx, p, power) end end
  elseif power>0 and not over(s) then
    powers[name](s, ctx, name, power)
  end
end
local function strike(s, ctx, name, move, dice)
  log(s, {kind='strike', monster=name})
  local m = s.monsters[name]
  if not anyoneAt(s, m.space) then
    local p = closestPerson(s, ctx, name)
    if p then
      local from = m.space
      moveMonster(s, ctx, name, p.space, move, true)
      if m.space~=from and inGame(s, name) then log(s, {kind='move', monster=name, from=from, to=m.space}) end
    end
  end
  if not over(s) and inGame(s, name) then attack(s, ctx, name, dice) end
end

local events = {}
events['frenzy-and-walk'] = function(s, ctx)
  H.passFrenzy(s)
  for _,name in ipairs(sortedKeys(s.villagers)) do
    local from = s.villagers[name]
    if from then s.villagers[name] = walkToward(s, ctx, from, data().villagers[name], 1, false, false); safeCheck(s, name) end
  end
end
events['villager'] = function(s, ctx, card) s.villagers[card.villager] = card.place; safeCheck(s, card.villager) end
events['dracula-gaze'] = function(s, ctx)
  local target = s.monsters.dracula.space
  local dist = H.distances(s, target, false)
  local best, ties = nil, {}
  for _,p in ipairs(people(s)) do
    local d = dist[p.space]
    if d then if best==nil or d<best then best = d; ties = {p} elseif d==best then ties[#ties+1] = p end end
  end
  if best==nil or best==0 then return end
  local p = #ties>1 and ctx.choose('gaze', ties, {}) or ties[1]
  if p.hero then s.heroes[p.hero].space = walkToward(s, ctx, p.space, target, 3, false, false); return end
  for _=1,3 do -- a Villager pulled past their safe place is safe as soon as they reach it
    local at = s.villagers[p.villager]
    if not at or at==target then break end
    s.villagers[p.villager] = walkToward(s, ctx, at, target, 1, false, false); safeCheck(s, p.villager)
  end
end
events['dracula-sunrise'] = function(s) s.monsters.dracula.space = data().monsters.dracula.start end
events['dracula-bat'] = function(s) local hero = current(s); if hero.space then s.monsters.dracula.space = hero.space end end
events['mummy-soul'] = function(s, ctx)
  if s.soul==nil then s.soul = s.turn end
  local hero = s.heroes[s.soul]
  if hero.space then hero.space = walkToward(s, ctx, hero.space, s.monsters.mummy.space, 3, false, false) end
end
events['frankenstein-meeting'] = function(s, ctx) moveMonster(s, ctx, 'bride', s.monsters.frankenstein.space, 2, false) end
events['creature-retreat'] = function(s, ctx, card) s.monsters.creature.space = card.place end
events['wolfman-hunt'] = function(s, ctx)
  if s.hunted==nil then s.hunted = s.turn end
  local hero = s.heroes[s.hunted]
  if hero.space then moveMonster(s, ctx, 'wolfman', hero.space, 3, false) end
end
events['invisibleman-thief'] = function(s, ctx)
  local best, ties = 0, {}
  for _,space in ipairs(sortedKeys(s.at)) do
    local n = #s.at[space]
    if n>best then best = n; ties = {space} elseif n==best and n>0 then ties[#ties+1] = space end
  end
  if best==0 then return end
  local space = #ties>1 and ctx.choose('thief', ties, {}) or ties[1]
  s.monsters.invisibleman.space = space
  for _,id in ipairs(s.at[space]) do s.discard[#s.discard+1] = id end
  s.at[space] = {}
end

local function defaultRoll(n)
  local out = {}
  for k=1,n do local r = math.random(6); out[k] = r<=3 and 'hit' or (r<=5 and 'blank' or 'power') end
  return out
end
local function defaultChoose(kind, options) return options[1] end
local function nextTurn(s)
  s.turn = s.turn % #s.heroes + 1
  local hero = current(s)
  if not hero.space then hero.space = 'Hospital'; log(s, {kind='hero-returns', hero=s.turn}) end
  s.actions = heroActions(s, s.turn)
  s.phase = 'hero'
end

function H.monsterPhase(s, opts)
  if s.phase~='monster' then return false, 'not the Monster Phase' end
  opts = opts or {}
  s.lastLog = {}
  local ctx = {roll=opts.roll or defaultRoll, choose=opts.choose or defaultChoose}
  s.revision = s.revision+1
  if s.skipMonster then s.skipMonster = nil; log(s, {kind='skipped'}); nextTurn(s); return true end
  if #s.monsterDeck==0 then s.phase = 'lost'; s.reason = 'time'; return true end
  local id = table.remove(s.monsterDeck, 1)
  local card = H.card(s, id)
  log(s, {kind='draw', card=id})
  for _=1,card.items or 0 do drawItem(s) end
  local eventMonster = nil
  if card.event then
    local ev = data().events[card.event]
    if ev.monster and not inGame(s, ev.monster) then log(s, {kind='event-ignored', event=card.event})
    else eventMonster = ev.monster; events[card.event](s, ctx, card); log(s, {kind='event', event=card.event, card=id}) end
  end
  for _,symbol in ipairs(card.strike or {}) do
    if over(s) then break end
    local name = symbol==FRENZY and s.frenzy or symbol
    if inGame(s, name) and not (name==eventMonster and symbol~=FRENZY) then strike(s, ctx, name, card.move, card.dice) end
  end
  s.monsterDiscard[#s.monsterDiscard+1] = id
  if not over(s) then nextTurn(s) end
  return true
end

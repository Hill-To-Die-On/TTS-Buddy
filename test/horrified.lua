-- Checks on the drafted Horrified (Universal Monsters) table profile and game data (a suite of its own in src/run-lua.js).
dofile('tts/horrified/profile.lua')
local P = HorrifiedProfile
local function eq(a,b,label) assert(a==b,(label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function count(t) local n = 0 for _ in pairs(t) do n = n+1 end return n end

eq(P.trust, 'drafted'); eq(P.workshopId, '3455832020'); eq(P.set, 'Universal Monsters')
eq(P.rules.trust, 'drafted', 'the rules stay drafted until played'); eq(P.data.trust, 'drafted')
-- Every GUID anywhere in the profile is six hex digits.
local guidKeys = {guid=true, figure=true, mat=true, badge=true, object=true, controller=true, zone=true, model=true, pdf=true}
local seen = 0
local function walk(t, path)
  for k,v in pairs(t) do
    if type(v)=='table' then walk(v, path..'.'..tostring(k))
    elseif guidKeys[k] or (type(k)=='number' and string.match(path, '%.guids$')) then
      assert(type(v)=='string' and string.match(v, '^%x%x%x%x%x%x$'), path..'.'..tostring(k)..' is not a GUID: '..tostring(v))
      seen = seen+1
    end
  end
end
walk(P, 'profile')
assert(seen>60, 'the profile names its objects by GUID')
-- Every mapping says how it was worked out and how sure it is.
local sure = {high=true, medium=true, low=true}
local function marked(t, label)
  assert(type(t.how)=='string' and t.how~='', label..' says how it was worked out')
  assert(sure[t.sure], label..' says how sure it is')
end
for _,group in ipairs({'seats', 'heroes', 'monsters', 'markers', 'decks', 'monsterTokens', 'locations'}) do
  for name,entry in pairs(P[group]) do marked(entry, group..'.'..name) end
end
for i,v in ipairs(P.villagers) do marked(v, 'villager '..i) end
-- Seats and heroes: each hero at exactly one seat, with its own figure.
local heroSeats, figures = {}, {}
for colour,seat in pairs(P.seats) do
  if seat.hero then
    assert(P.heroes[seat.hero], colour..' seat names a known hero')
    assert(not heroSeats[seat.hero], seat.hero..' sits at one seat only')
    heroSeats[seat.hero] = colour
  end
end
eq(count(heroSeats), 7); eq(count(P.heroes), 7)
for name,hero in pairs(P.heroes) do
  assert(not figures[hero.figure], name..' has its own figure'); figures[hero.figure] = true
  assert(P.locations[hero.start], name..' starts at a known place: '..tostring(hero.start))
  assert(hero.actions>=3 and hero.actions<=5, name..' has 3 to 5 actions')
end
-- Monsters and villagers.
eq(count(P.monsters), 7)
for name,m in pairs(P.monsters) do assert(m.frenzyOrder>=1 and m.frenzyOrder<=6, name..' has a Frenzy Order') end
eq(#P.villagers, 10)
local villagerGuids = {}
for _,v in ipairs(P.villagers) do
  assert(not villagerGuids[v.guid], v.name..' has its own GUID'); villagerGuids[v.guid] = true
  assert(P.locations[v.safe], v.name..' has a known safe place: '..v.safe)
  assert(P.locations[v.appears], v.name..' appears at a known place: '..v.appears)
end
-- Placed locations lie on the board.
local placed = 0
for name,l in pairs(P.locations) do
  if l.x then placed = placed+1; assert(math.abs(l.x)<20 and math.abs(l.z)<20, name..' lies on the board') end
end
assert(placed>=15, 'at least the fifteen item locations are placed')
eq(#P.dice.guids, 3); eq(P.decks.monster.cards, 30); eq(P.decks.perk.cards, 20); eq(P.items.bag.count, 60)

-- Game data read from the cached images (data.lua): consistent with itself and with the profile.
dofile('tts/horrified/data.lua')
local D = HorrifiedData
eq(D.trust, 'drafted')
for _,key in ipairs({'board', 'tablet'}) do marked(D[key], key) end
for name,m in pairs(D.monsters) do marked(m, 'monster '..name); eq(m.order, P.monsters[name].frenzyOrder, name..' Frenzy Order') end
-- Board: every space has a kind; every path joins two known spaces; water spaces are reached by water paths only.
local kinds = {place=true, street=true, bridge=true, water=true}
for name,sp in pairs(D.board.spaces) do assert(kinds[sp.kind], name..' has a kind') end
eq(count(D.board.spaces), 26, 'spaces on the board')
local adj = {}
for _,p in ipairs(D.board.paths) do
  for i=1,2 do local sp = D.board.spaces[p[i]]; assert(sp, 'path end '..tostring(p[i])..' is a space'); assert(sp.kind~='water', 'lit paths stay out of the water: '..p[i]) end
  adj[p[1]] = adj[p[1]] or {}; adj[p[2]] = adj[p[2]] or {}; adj[p[1]][p[2]] = true; adj[p[2]][p[1]] = true
end
for _,p in ipairs(D.board.waterPaths) do
  assert(D.board.spaces[p[1]].kind=='water', 'a water path starts in the water: '..p[1]); assert(D.board.spaces[p[2]], p[2]..' is a space')
end
-- Every land space can be walked to from the Hospital.
local seenSpace, queue = {Hospital=true}, {'Hospital'}
while #queue>0 do local at = table.remove(queue, 1); for n in pairs(adj[at] or {}) do if not seenSpace[n] then seenSpace[n] = true; queue[#queue+1] = n end end end
for name,sp in pairs(D.board.spaces) do if sp.kind~='water' then assert(seenSpace[name], name..' can be walked to') end end
-- Every space has a world position, from the profile or from the data.
for name,sp in pairs(D.board.spaces) do
  local l = P.locations[name]; local x = sp.x or (l and l.x)
  assert(type(x)=='number', name..' has a world position')
end
for name in pairs(P.locations) do assert(D.board.spaces[name], name..' from the profile is a board space') end
-- 30 Monster cards (IDs 10800-10829) and 20 Perk cards (10900-10919).
local strikers = {frenzy=true}; for name in pairs(D.monsters) do strikers[name] = true end
local villagerAt = {}; for _,v in ipairs(P.villagers) do villagerAt[v.name] = v.appears end
local placed, monsterEvents = 0, {}
for id=10800,10829 do
  local c = D.monsterCards[id]; assert(c, 'Monster card '..id)
  assert(c.items>=0 and c.items<=3 and c.move>=1 and c.move<=3 and c.dice>=1 and c.dice<=3, id..' numbers')
  local ev = D.events[c.event]; assert(ev, id..' has a known event')
  for _,m in ipairs(c.strike) do assert(strikers[m], id..' strikes with a known Monster: '..m); assert(m~=ev.monster, id..': the event Monster is not also in the strike') end
  if c.event=='villager' then eq(c.place, villagerAt[c.villager], c.villager..' arrives where the mod puts them'); placed = placed+1 end
  if ev.monster then monsterEvents[c.event] = (monsterEvents[c.event] or 0)+1 end
  if c.event=='creature-retreat' then eq(D.board.spaces[c.place].kind, 'water', id..' sends the Creature to water') end
end
eq(count(D.monsterCards), 30); eq(placed, 10, 'one card per Villager')
eq(monsterEvents['dracula-gaze']+monsterEvents['dracula-sunrise']+monsterEvents['dracula-bat'], 3, 'three Dracula events')
for _,e in ipairs({'mummy-soul','frankenstein-meeting','creature-retreat','wolfman-hunt','invisibleman-thief'}) do eq(monsterEvents[e], 3, e) end
for id=10900,10919 do assert(D.perks[D.perkCards[id]], 'Perk card '..id..' is known') end
eq(count(D.perkCards), 20)
-- Mats.
eq(#D.monsters.dracula.coffins, 4); eq(#D.evidence, 5); eq(#D.cureSpots, 6); eq(#D.tablet.spots, 7)
eq(D.boatPath[1], 'start'); eq(D.boatPath[#D.boatPath], 'blue', 'the Lair is the last blue cross'); eq(#D.boatPath, 20)
local colours = {}; for i=2,#D.boatPath do colours[D.boatPath[i]] = (colours[D.boatPath[i]] or 0)+1 end
eq(colours.blue, 7); eq(colours.red, 6); eq(colours.yellow, 6)
eq(D.dice.hit+D.dice.blank+D.dice.power, 6)
for name,h in pairs(P.heroes) do eq(D.heroes[name].actions, h.actions, name..' actions'); eq(D.heroes[name].start, h.start, name..' start') end
for _,v in ipairs(P.villagers) do eq(D.villagers[v.name], v.safe, v.name..' safe place') end
for name,item in pairs(D.items) do
  eq(P.items.strengthsKnown[name], item.strength, name..' strength agrees with the profile')
  assert(item.colour=='red' or item.colour=='blue' or item.colour=='yellow', name..' colour')
end
print('Horrified drafted profile tests passed')

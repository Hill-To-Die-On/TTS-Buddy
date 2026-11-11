-- Checks on the drafted Horrified (Universal Monsters) table profile. Run from test/workshop.lua until a suite of its
-- own is registered in src/run-lua.js.
dofile('tts/horrified/profile.lua')
local P = HorrifiedProfile
local function eq(a,b,label) assert(a==b,(label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function count(t) local n = 0 for _ in pairs(t) do n = n+1 end return n end

eq(P.trust, 'drafted'); eq(P.workshopId, '3455832020'); eq(P.set, 'Universal Monsters')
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
print('Horrified drafted profile tests passed')

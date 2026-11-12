-- Checks on the drafted Imperial Assault 3D table profile (tts/imperial-assault/profile.lua).
dofile('tts/imperial-assault/profile.lua')
local P = IAProfile
local function eq(a, b, label) assert(a==b, (label or 'value')..': '..tostring(a)..' ~= '..tostring(b)) end
local function count(t) local n = 0 for _ in pairs(t) do n = n+1 end return n end
local function guid(v) return type(v)=='string' and string.match(v, '^%x%x%x%x%x%x$')~=nil end

eq(P.trust, 'drafted'); eq(P.workshopId, '1595192931')
local sure = {high=true, medium=true, low=true}
for _,key in ipairs({'saved', 'survey', 'assetsCached', 'gmArea', 'controls', 'campaignBags', 'core', 'campaignLogs', 'hidden', 'pieces', 'trackers', 'pdfs', 'mapTable', 'aftermath'}) do
  local t = P[key]
  assert(type(t)=='table' and type(t.how)=='string' and sure[t.sure], key..' says how it was worked out and how sure it is')
end
for colour,s in pairs(P.seats) do assert(type(s.how)=='string' and sure[s.sure], colour..' seat is marked'); assert(guid(s.hand), colour..' hand zone GUID') end
eq(P.seats.Black.gm, true, 'Black is the games master'); eq(P.seats.Black.side, 'imperial')
local rebels = 0 for _,s in pairs(P.seats) do if s.side=='rebel' then rebels = rebels+1 end end
eq(rebels, 4, 'four Rebel seats')
-- Every GUID-looking field is six hex digits.
local checked = 0
local function walk(t, path)
  for k,v in pairs(t) do
    if type(v)=='table' then walk(v, path..'.'..tostring(k))
    elseif type(k)=='string' and (k=='guid' or k=='hand' or k=='mat' or k=='bag' or k=='fog' or k=='model' or k=='tile' or k=='storyCard' or k=='storyDeck') then
      assert(guid(v), path..'.'..k..' is a GUID: '..tostring(v)); checked = checked+1
    end
  end
end
walk(P, 'profile')
assert(checked>30, 'the profile names its objects by GUID')
for _,g in ipairs(P.core.agendas) do assert(guid(g)) end
eq(#P.core.agendas, 7); eq(#P.core.imperialClasses, 3); eq(count(P.core.heroSheets), 6)
-- Units and heroes: numbers that make sense.
local colours = {yellow=true, blue=true, green=true, red=true, black=true, white=true}
for name,u in pairs(P.units) do
  assert(u.health>0 and u.group>=1 and u.group<=3, name..' health and group size')
  for _,d in ipairs(u.attack) do assert(colours[d] and d~='black' and d~='white', name..' attacks with attack dice') end
  for _,d in ipairs(u.defence) do assert(d=='black' or d=='white', name..' defends with defence dice') end
end
eq(P.units['Stormtrooper'].group, 3); eq(P.units['Stormtrooper'].health, 3)
for name,h in pairs(P.heroes) do assert(h.health>=10 and h.endurance>=4, name..' health and endurance') end
eq(P.mapTable.active, P.mapTable.models3d+P.mapTable.images2d, 'the map table adds up')
assert(P.assetsCached.count>0 and P.assetsCached.count<=P.assetsCached.of, 'the cache count is recorded')
-- Aftermath's grid exists, from the Campaign Guide, but is not placed on the table: the mod's 3D model differs.
local grid = P.aftermath.grid
eq(type(grid), 'table', 'the Aftermath grid entry'); eq(grid.file, 'maps/aftermath.lua'); eq(grid.placed, false, 'placed on the table')

print('Imperial Assault profile tests passed')

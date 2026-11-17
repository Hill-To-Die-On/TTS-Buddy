-- Imperial Assault: the Rebel team plan (strategy phase S4, docs/strategy.md) measured on whole missions, offline in
-- Fengari. Plays one mission over a run of seeds with every Rebel hero a Rebel Buddy (IARebel, one hero a seat), or with
-- a scripted person on the first hero (team=person), against Buddy's Imperial player, and prints one line a game, so
-- two runs on the same seeds can be paired. Development tool, not part of npm test:
--
--   node node_modules/fengari-node-cli/src/lua-cli.js test/bench/ia-plan-run.lua MISSION HEROES FIRST COUNT MODE [TEAM]
--
-- MISSION a mission id; HEROES comma-separated (jyn,gaarkhan); FIRST and COUNT the seeds; MODE floor (today's player)
-- or plan (the Rebel team plan steering the Rebel Buddies); TEAM buddies (default) or person (a scripted person on the
-- first hero, the Rebel Buddy on the rest).
-- Each line: seed, winner, ending, rounds, and for Target of Opportunity the round the Cell door opened, the Rebel
-- attacks on the Archive door, its damage at the end and whether the core fell; with plan, the planning time per
-- decision (median and worst, ms) and the number of plans made.
local IDS = {'aftermath', 'a-new-threat', 'a-simple-task', 'breaking-point', 'brushfire', 'captured', 'chain-of-command',
  'desperate-hour', 'drawn-in', 'fly-solo', 'friends-of-old', 'generous-donations', 'high-moon', 'homecoming',
  'imperial-hospitality', 'impounded', 'incoming', 'indebted', 'last-stand', 'loose-cannon', 'luxury-cruise',
  'means-of-production', 'sorry-about-the-mess', 'target-of-opportunity', 'temptation', 'the-source', 'the-spice-job',
  'under-siege', 'vipers-den', 'wanted'}
local mission, heroText, first, count, mode, teamKind = arg[1], arg[2], tonumber(arg[3]), tonumber(arg[4]), arg[5], arg[6] or 'buddies'
assert(mission and heroText and first and count and (mode=='floor' or mode=='plan'), 'usage: MISSION HEROES FIRST COUNT floor|plan [buddies|person]')
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile('tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel'}) do dofile('tts/imperial-assault/player/'..f..'.lua') end
dofile('tts/strategy/core.lua')
dofile('tts/strategy/explain.lua')
dofile('tts/imperial-assault/strategy/roles.lua')
dofile('tts/imperial-assault/strategy/situation.lua')
dofile('tts/imperial-assault/strategy/rebel-plan.lua')
dofile('tts/imperial-assault/player/match.lua')
local M, T = IAMatch, IATactics

local heroes = {}
for h in heroText:gmatch('[^,]+') do heroes[#heroes+1] = h end

local function median(list)
  if #list==0 then return 0 end
  local c = {}
  for i,v in ipairs(list) do c[i] = v end
  table.sort(c)
  local n = #c
  if n%2==1 then return c[(n+1)/2] end
  return (c[n/2]+c[n/2+1])/2
end

for seed=first,first+count-1 do
  local rebels = {}
  for i,h in ipairs(heroes) do
    rebels[i] = {id='seat-'..i, kind=(teamKind=='person' and i==1) and 'person' or 'buddy', heroes={h}}
  end
  local m = M.new{mission=IAMissions[mission], heroes=heroes, seed=seed, rebels=rebels, plan=mode=='plan'}
  local cellAt, doorAttacks, doorDamage = nil, 0, 0
  local base = M.rebelChoice
  M.rebelChoice = function(mm, legal)
    local c = base(mm, legal)
    if c and c.type=='attack' and c.target=='archive-door' then doorAttacks = doorAttacks+1 end
    return c
  end
  local ok, err = pcall(function()
    while M.step(m) do
      if m.steps>=5000 or m.turns>=15000 then m.over, m.stalled = true, true break end
      local d = m.s.doors['cell-door']
      if d and d.open and not cellAt then cellAt = m.s.round end
      local o = m.s.objects and m.s.objects['archive-door']
      if o then doorDamage = math.max(doorDamage, o.alive and (o.damage or 0) or 8) end
    end
  end)
  M.rebelChoice = base
  local times = m.planTimes or {}
  local worst = 0
  for _,t in ipairs(times) do if t>worst then worst = t end end
  if not ok then
    print(string.format('seed=%d error=%q', seed, tostring(err)))
  else
    print(string.format('seed=%d winner=%s ending=%s rounds=%s stalled=%s cell=%s doorAttacks=%d doorDamage=%d core=%s plans=%d planMedianMs=%.0f planWorstMs=%.0f rebelMs=%.0f',
      seed, tostring(m.winner), tostring(m.ending), tostring(m.endRound or m.s.round), tostring(m.stalled or false),
      tostring(cellAt or '-'), doorAttacks, doorDamage, tostring(m.ending=='core-destroyed'), #times, 1000*median(times), 1000*worst,
      1000*m.stats.time.rebel/math.max(1, m.stats.choices.rebel)))
  end
  io.stdout:flush()
end

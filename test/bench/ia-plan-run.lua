-- Imperial Assault: the team plans (strategy phases S4 and S5, docs/strategy.md) measured on whole missions, offline in
-- Fengari. Plays one mission over a run of seeds with every Rebel hero a Rebel Buddy (IARebel, one hero a seat), or with
-- a scripted person on the first hero (team=person), or with one scripted player on every hero (team=script), against
-- Buddy's Imperial player, and prints one line a game, so two runs on the same seeds can be paired. Development tool,
-- not part of npm test:
--
--   node node_modules/fengari-node-cli/src/lua-cli.js test/bench/ia-plan-run.lua MISSION HEROES FIRST COUNT MODE [TEAM] [EMPIRE] [READS]
--
-- MISSION a mission id; HEROES comma-separated (jyn,gaarkhan); FIRST and COUNT the seeds; MODE floor (today's Rebel
-- player) or plan (the Rebel team plan steering the Rebel Buddies); TEAM buddies (default), person (a scripted person on
-- the first hero, the Rebel Buddy on the rest) or script (one scripted player on every hero, the S0 bench's party);
-- EMPIRE floor (default, today's Imperial player) or plan (the Imperial team plan steering it, strategy S5); READS none
-- (default), rebel, imperial or both: which planners keep an opponent model and plan with its reads (strategy S6,
-- IAMatch.new{reads=}); each line then adds each side's read time (median and worst, ms) and its worst planning
-- decision with the read included (decisionWorstMs, idecisionWorstMs).
-- Each line: seed, winner, ending, rounds, and for Target of Opportunity the round the Cell door opened, the Rebel
-- attacks on the Archive door, its damage at the end and whether the core fell; Under Siege's sites secured and
-- Breaking Point's caches destroyed; with plan, each side's planning time per decision (median and worst, ms) and the
-- number of plans made. With the Imperial plan, a last line lists every Imperial planning decision of the run (ms).
local IDS = {'aftermath', 'a-new-threat', 'a-simple-task', 'breaking-point', 'brushfire', 'captured', 'chain-of-command',
  'desperate-hour', 'drawn-in', 'fly-solo', 'friends-of-old', 'generous-donations', 'high-moon', 'homecoming',
  'imperial-hospitality', 'impounded', 'incoming', 'indebted', 'last-stand', 'loose-cannon', 'luxury-cruise',
  'means-of-production', 'sorry-about-the-mess', 'target-of-opportunity', 'temptation', 'the-source', 'the-spice-job',
  'under-siege', 'vipers-den', 'wanted'}
local mission, heroText, first, count, mode = arg[1], arg[2], tonumber(arg[3]), tonumber(arg[4]), arg[5]
local teamKind, empire, readsArg = arg[6] or 'buddies', arg[7] or 'floor', arg[8] or 'none'
local READS = {none=false, rebel='rebel', imperial='imperial', both=true}
assert(mission and heroText and first and count and (mode=='floor' or mode=='plan') and (empire=='floor' or empire=='plan')
  and READS[readsArg]~=nil, 'usage: MISSION HEROES FIRST COUNT floor|plan [buddies|person|script] [floor|plan] [none|rebel|imperial|both]')
dofile('tts/imperial-assault/maps/map.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/maps/'..id..'.lua') end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile('tts/imperial-assault/tactics/'..f..'.lua') end
dofile('tts/imperial-assault/missions/mission.lua')
for _,id in ipairs(IDS) do dofile('tts/imperial-assault/missions/'..id..'.lua') end
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile('tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel'}) do dofile('tts/imperial-assault/player/'..f..'.lua') end
dofile('tts/strategy/core.lua')
dofile('tts/strategy/explain.lua')
dofile('tts/strategy/opponent.lua')
dofile('tts/imperial-assault/strategy/roles.lua')
dofile('tts/imperial-assault/strategy/situation.lua')
dofile('tts/imperial-assault/strategy/rebel-plan.lua')
dofile('tts/imperial-assault/strategy/imperial-plan.lua')
dofile('tts/imperial-assault/strategy/reads.lua')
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
local function worstOf(list)
  local w = 0
  for _,t in ipairs(list) do if t>w then w = t end end
  return w
end

local allImperial = {}
for seed=first,first+count-1 do
  local rebels = nil
  if teamKind~='script' then
    rebels = {}
    for i,h in ipairs(heroes) do
      rebels[i] = {id='seat-'..i, kind=(teamKind=='person' and i==1) and 'person' or 'buddy', heroes={h}}
    end
  end
  local m = M.new{mission=IAMissions[mission], heroes=heroes, seed=seed, rebels=rebels, plan=mode=='plan',
    imperialPlan=empire=='plan', reads=READS[readsArg]}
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
  local itimes = m.plans.imperial and m.plans.imperial.times or {}
  local caches = 0
  for id,o in pairs(m.s.objects or {}) do if o.kind=='cache' and not o.alive then caches = caches+1 end end
  -- Under Siege: the runner counts a site each round it is held (secured); sites is how many different ones
  local seen, sites = {}, 0
  for _,f in ipairs(m.facts or {}) do
    if f.on=='secured' and f.side=='imperial' and f.target and not seen[f.target] then seen[f.target] = true; sites = sites+1 end
  end
  if not ok then
    print(string.format('seed=%d error=%q', seed, tostring(err)))
  else
    print(string.format('seed=%d winner=%s ending=%s rounds=%s stalled=%s cell=%s doorAttacks=%d doorDamage=%d core=%s secured=%s sites=%d caches=%d plans=%d planMedianMs=%.0f planWorstMs=%.0f iplans=%d iplanMedianMs=%.0f iplanWorstMs=%.0f rebelMs=%.0f imperialMs=%.0f',
      seed, tostring(m.winner), tostring(m.ending), tostring(m.endRound or m.s.round), tostring(m.stalled or false),
      tostring(cellAt or '-'), doorAttacks, doorDamage, tostring(m.ending=='core-destroyed'),
      tostring((m.tracker.counters or {}).secured or "-"), sites, caches, #times, 1000*median(times), 1000*worstOf(times),
      #itimes, 1000*median(itimes), 1000*worstOf(itimes),
      1000*m.stats.time.rebel/math.max(1, m.stats.choices.rebel), 1000*m.stats.time.imperial/math.max(1, m.stats.choices.imperial)))
    if readsArg~='none' then
      local rp, ip = m.plans.rebel or {}, m.plans.imperial or {}
      print(string.format('seed=%d reads=%s readMedianMs=%.0f readWorstMs=%.0f decisionWorstMs=%.0f ireadMedianMs=%.0f ireadWorstMs=%.0f idecisionWorstMs=%.0f',
        seed, readsArg, 1000*median(rp.readTimes or {}), 1000*worstOf(rp.readTimes or {}), 1000*worstOf(rp.decisionTimes or {}),
        1000*median(ip.readTimes or {}), 1000*worstOf(ip.readTimes or {}), 1000*worstOf(ip.decisionTimes or {})))
    end
  end
  for _,t in ipairs(itimes) do allImperial[#allImperial+1] = t end
  io.stdout:flush()
end
-- every Imperial planning decision of the run, for the median and worst over all of them
if #allImperial>0 then
  local ms = {}
  for i,t in ipairs(allImperial) do ms[i] = string.format('%.0f', 1000*t) end
  print(string.format('imperialPlanning decisions=%d medianMs=%.0f worstMs=%.0f all=%s', #allImperial, 1000*median(allImperial),
    1000*worstOf(allImperial), table.concat(ms, ',')))
end

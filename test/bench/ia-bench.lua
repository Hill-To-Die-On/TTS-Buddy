-- Imperial Assault benchmark engine: whole missions through the real tactics rules, mission tracker and players, for
-- ia-bench.mjs (run in Fengari, one Lua state per worker). IABench.missions() lists the missions that have a grid;
-- IABench.play(json) plays one and returns its result as JSON.
local root = IABENCH_ROOT or ''
dofile(root..'tts/workshop/json.lua')
dofile(root..'tts/imperial-assault/maps/map.lua')
for _,f in ipairs(IABENCH_MAPS or {'aftermath.lua'}) do dofile(root..'tts/imperial-assault/maps/'..f) end
for _,f in ipairs({'dice', 'units', 'map', 'sight', 'rules'}) do dofile(root..'tts/imperial-assault/tactics/'..f..'.lua') end
dofile(root..'tts/imperial-assault/missions/mission.lua')
for _,f in ipairs(IABENCH_MISSIONS or {'aftermath.lua'}) do dofile(root..'tts/imperial-assault/missions/'..f) end
for _,f in ipairs({'cards', 'record', 'upgrades'}) do dofile(root..'tts/imperial-assault/campaign/'..f..'.lua') end
for _,f in ipairs({'runner', 'rules', 'effects'}) do dofile(root..'tts/imperial-assault/runner/'..f..'.lua') end
for _,f in ipairs({'eval', 'view', 'imperial', 'rebel', 'match', 'campaign'}) do dofile(root..'tts/imperial-assault/player/'..f..'.lua') end

local J = Workshop.json
IABench = {}

function IABench.missions()
  local out = {}
  for id,m in pairs(IAMissions) do
    if type(m)=='table' and m.map and m.map.grid and IAMap.maps[m.map.grid] and m.setup then out[#out+1] = id end
  end
  table.sort(out)
  return J.encode(J.array(out))
end

-- Objective steps (strategy phase S0). A step is reached when a fact the tracker heard matches it, an event fires, or a
-- Rebel ending ends the mission; its round is the first round that happened. Steps are derived from the mission script:
-- every event a fact sets off (not the clock alone), then each Rebel ending. A mission in STEPS has its own list instead,
-- because the chain the Rebels need is finer than the script's events (Target of Opportunity: the terminal test, the
-- Cell door unlocked, the Cell door opened, the Saboteurs joined, the Archive door opened, the data core destroyed).
-- A step is {id=, label=, fact={on=, field=value...}} or {id=, label=, event=id} or {id=, label=, ending=id}.
local STEPS = {
  ['target-of-opportunity'] = {
    {id='terminal-test', label='terminal test passed', fact={on='interacted', target='terminal', result='pass'}},
    {id='cell-unlocked', label='Cell door unlocked', event='cell-unlocked'},
    {id='cell-opened', label='Cell door opened', fact={on='doorOpened', door='cell-door'}},
    {id='saboteurs-joined', label='Saboteurs joined', event='finish-the-job'},
    {id='archive-opened', label='Archive door opened', fact={on='doorOpened', door='archive-door'}},
    {id='core-destroyed', label='data core destroyed', ending='core-destroyed'},
  },
}

local TIME_ONLY = {startOfRound=true, endOfRound=true}
local function stepsFor(mission)
  if STEPS[mission.id] then return STEPS[mission.id] end
  local out = {}
  for _,e in ipairs(mission.events or {}) do
    local w = e.when
    if w and not (w.on and TIME_ONLY[w.on]) and not (w.any and not w.on) then
      out[#out+1] = {id=e.id, label=(e.text or e.id), event=e.id}
    end
  end
  for _,en in ipairs(mission.endings or {}) do
    if en.winner=='rebel' then out[#out+1] = {id=en.id, label=(en.text or en.id), ending=en.id} end
  end
  return out
end

local function factMatches(spec, fact)
  for k,v in pairs(spec) do if fact[k]~=v then return false end end
  return true
end

-- What the tracker hears, kept for the steps. IAMission.notify and IAMission.choose are the runner's only routes to
-- the tracker (global lookups at call time), so wrapping them records every fact and event without touching the runner.
local recorder = nil
local realNotify, realChoose = IAMission.notify, IAMission.choose
local function record(out, fact)
  local rec = recorder
  if not rec or type(out)~='table' then return end
  local round = (fact and fact.round) or (rec.m and rec.m.s and rec.m.s.round) or 1
  for _,ev in ipairs(out.events or {}) do if rec.events[ev.id]==nil then rec.events[ev.id] = round end end
end
IAMission.notify = function(tracker, fact, ...)
  local out = realNotify(tracker, fact, ...)
  if recorder and type(fact)=='table' then
    local f = {}
    for k,v in pairs(fact) do f[k] = v end
    f.round = f.round or (recorder.m and recorder.m.s and recorder.m.s.round) or 1
    recorder.facts[#recorder.facts+1] = f
  end
  record(out, fact)
  return out
end
IAMission.choose = function(tracker, ...)
  local out = realChoose(tracker, ...)
  record(out, nil)
  return out
end

-- The last choices made, for a game that stalls: IARunner.act is the one route every choice takes (a global lookup at call time).
local KEEP = 8
local lastChoices = nil
local realAct = IARunner.act
IARunner.act = function(r, choice, ...)
  if lastChoices and type(choice)=='table' then
    lastChoices[#lastChoices+1] = (choice.key or '?')..' (round '..tostring(r.s.round)..')'
    if #lastChoices>KEEP then table.remove(lastChoices, 1) end
  end
  return realAct(r, choice, ...)
end

local function objectivesOf(rec, m, result)
  local out = {}
  for _,step in ipairs(stepsFor(m.mission)) do
    local round = nil
    if step.fact then
      for _,f in ipairs(rec.facts) do if factMatches(step.fact, f) then round = f.round break end end
    elseif step.event then
      round = rec.events[step.event]
    elseif step.ending then
      if m.ending==step.ending then round = m.endRound or m.s.round end
    end
    out[#out+1] = {id=step.id, label=step.label, round=round or J.null}
  end
  return J.array(out)
end

function IABench.play(text)
  local g = J.decode(text)
  local settings, why = IAImperial.settings(g.settings or {})
  if not settings then error(why) end
  local rebel, why2 = IARebel.settings(g.rebelSettings or {})
  if not rebel then error(why2) end
  local rec = {facts={}, events={}}
  recorder = rec
  lastChoices = {}
  local made, m = pcall(IAMatch.new, {mission=IAMissions[g.mission], seed=g.seed, heroes=g.heroes, activations=g.activations,
    settings=settings, rebelSettings=rebel, check=g.check, rebels=g.rebels, accept=g.accept})
  if not made then recorder = nil; error(m, 0) end
  rec.m = m
  local ok, result = pcall(IAMatch.play, m, g.stepCap or 3000)
  recorder = nil
  local last = lastChoices
  lastChoices = nil
  if not ok then return J.encode({seed=g.seed, mission=g.mission, error=tostring(result)}) end
  local counters = {}
  for k,v in pairs(m.tracker.counters or {}) do if type(v)=='number' then counters[k] = v end end
  local questions = {}
  for _,q in ipairs(result.questions) do questions[q.kind] = (questions[q.kind] or 0)+1 end
  return J.encode({seed=g.seed, mission=g.mission, winner=result.winner or J.null, ending=result.ending or J.null,
    rounds=result.rounds, stalled=result.stalled or false, steps=result.steps, choices=result.choices, time=result.time,
    slowest=result.slowest, questions=questions, chosen=J.array(result.chosen or {}), objectsLeft=result.objectsLeft,
    heroesWounded=result.heroesWounded, imperialDefeated=result.imperialDefeated, threatSpent=result.threatSpent,
    refused=result.refused, heroes=J.array(g.heroes or {}), proposals=result.proposals, declined=result.declined,
    waits=result.waits, byController=result.byController, unsupported=result.unsupported,
    objectives=objectivesOf(rec, m, result), kills=result.imperialDefeated, wounds=result.heroesWounded, counters=counters,
    stall=result.stalled and {round=result.rounds, steps=result.steps, last=J.array(last or {})} or J.null})
end

-- A whole Core campaign (IACampaignPlay): {seed, heroes, buddy, imperialClass, settings, rebelSettings, stepLimit}.
function IABench.campaign(text)
  local g = J.decode(text)
  local settings, why = IAImperial.settings(g.settings or {})
  if not settings then error(why) end
  local rebel, why2 = IARebel.settings(g.rebelSettings or {})
  if not rebel then error(why2) end
  local t0 = os.clock and os.clock() or 0
  local ok, out = pcall(function()
    local cp = IACampaignPlay.new{seed=g.seed, heroes=g.heroes, buddy=g.buddy, imperialClass=g.imperialClass,
      settings=settings, rebelSettings=rebel, stepLimit=g.stepLimit, rebelStory=g.rebelStory}
    return IACampaignPlay.play(cp)
  end)
  if not ok then return J.encode({seed=g.seed, heroes=J.array(g.heroes or {}), error=tostring(out)}) end
  out.seconds = (os.clock and os.clock() or 0)-t0
  out.heroes = J.array(out.heroes or {})
  out.played = J.array(out.played or {})
  out.failures = J.array(out.failures or {})
  out.results = J.array(out.results or {})
  out.winner = out.winner or J.null
  return J.encode(out)
end
